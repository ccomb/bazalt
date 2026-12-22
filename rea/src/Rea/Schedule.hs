{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE TupleSections #-}

{- | What falls due, day by day: the commitments entered and those created
by terms, with what already fulfils them (ADR 0023).
-}
module Rea.Schedule (
    Row (..),
    Origin (..),
    Schedule (..),
    schedule,
    gatheredBy,
    about,
    contractOfRow,
    contractsOf,
    Progress (..),
    progress,
) where

import Commitment.Commitment (Commitment (..))
import Commitment.Fulfilment (Fulfilment (commitment, event))
import Contract.Contract (Contract (uuid))
import ContractType.Term (Amount (..), Effect (..), Share (..), Term (..), Trigger (..))
import Data.Containers.ListUtils (nubOrd)
import Data.Either (partitionEithers)
import Data.Foldable (asum, toList)
import Data.List (mapAccumL, nub, sortOn)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe, isNothing, listToMaybe)
import Data.Time.Calendar (Day)
import Data.UUID (UUID)
import Rea.Calendar (dayOf)
import Rea.Exchange (Links (..), contractOf, counted, fulfilledOf, links, lookupCommitment, promised)
import Rea.Problem (Problem (..))
import Rea.State (State (..))
import Rea.Status (countedBut, proposed)
import Rea.Terms (Addition (..), Created (..), Instalment (..), Outcome (..), Source (..), followedFrom, outcomes, rounded, termsOver)
import Type (Type (..))
import Typed.Type qualified as TType

-- | An amount that falls due on a day, and how much of it is settled.
data Row = Row
    { due :: Day
    , provider :: UUID
    , receiver :: UUID
    , resourceType :: UUID
    , amount :: Rational
    , settled :: Rational
    , commitment :: UUID
    , origin :: Origin
    }
    deriving (Eq, Show)

-- | Where the due date of a row comes from.
data Origin
    = -- | a term gave this part of an entered commitment its due date: the instalment it made
      ByTerm Instalment
    | -- | what no term gave a due date to falls due on the commitment's own date
      OnItsDate
    | -- | a commitment created by that term
      CreatedBy UUID Source
    deriving (Eq, Show)

{- | What a group holds when it is about a row, read more widely than
'gatheredBy': what made the row, the commitment that one is exchanged for
and, when no event made the row, the events that fulfil either side. A
document read from a delivery is thus about the price of a sale no term
dated. A row an event made keeps to that event: the instalment of one
delivery is not that of another delivery of the same order. Only the pair
an exchange was agreed as is read, not what is made within it: the money
owed for a volume is not that of one of its calls.
-}
about :: State -> Row -> [UUID]
about s row = nubOrd $ case row.origin of
    ByTerm i -> made i.source
    OnItsDate -> agreed row.commitment
    CreatedBy _ source -> made source
  where
    l = links s
    made = \case
        Agreed commitment -> agreed commitment
        Fulfilling event commitment -> event : pair commitment
    agreed commitment = pair commitment <> concatMap (map (.event) . l.fulfilling) (pair commitment)
    pair commitment = commitment : foldMap (toList . (.inReturnFor)) (Map.lookup commitment s.commitments) <> map (.uuid) (l.givenFor commitment)

{- | What puts a row in a group such as an invoice: what fired the term that
made it, or the commitment itself for what no term dated. An instalment thus
follows the call whose delivery fired it, not the money owed for the whole
volume, which several calls share.
-}
gatheredBy :: Row -> [UUID]
gatheredBy row = case row.origin of
    ByTerm i -> fired i.source
    OnItsDate -> [row.commitment]
    CreatedBy _ source -> fired source
  where
    fired source = case source of
        Agreed commitment -> [commitment]
        Fulfilling event commitment -> [event, commitment]

{- | The contract a row comes from: that of the commitment it dates, or of
the commitment that fired the term that made it, so that a tax carries the
contract of the sale it is owed on. A commitment in no contract gives none,
and so does one whose contract cannot be found: the schedule already lists
that among its problems.
-}
contractOfRow :: State -> Row -> Maybe UUID
contractOfRow s row = either (const Nothing) (fmap (.uuid)) . contractOf s =<< Map.lookup followed s.commitments
  where
    followed = case row.origin of
        ByTerm i -> followedFrom i.source
        OnItsDate -> row.commitment
        CreatedBy _ source -> followedFrom source

{- | The contracts an item belongs to: a contract itself, a commitment its
own, an event those of the commitments it fulfils. What pays a tax fulfils a
commitment no fact holds: it belongs to the contract of the sale the tax is
owed on, as the row of that tax does.
-}
contractsOf :: State -> UUID -> Either Problem [UUID]
contractsOf s = belonging
  where
    l = links s
    -- shared by every item asked, and read only when one names what a term created: first among what counts or waits, since a price cancelled and agreed again would hide the tax owed on it, then in the whole journal for what was cancelled with its sale
    firedBy = [Map.fromList [(c.uuid, followedFrom c.source) | c <- (snd (outcomes among (links among))).created] | among <- [countedBut (proposed s) s, s]]
    belonging u
        | Map.member u s.contracts = Right [u]
        | Map.member u s.events = nubOrd . concat <$> traverse (ofCommitment . (.commitment)) (l.fulfilledBy u)
        | otherwise = ofCommitment u
    ofCommitment c = map (.uuid) . toList <$> (contractOf s =<< lookupCommitment s (if Map.member c s.commitments then c else fromMaybe c (asum (map (Map.lookup c) firedBy))))

data Schedule = Schedule
    { rows :: [Row]
    , problems :: [Problem]
    }
    deriving (Eq, Show)

{- | Every due date of the journal, oldest first. What fulfils a commitment
settles its oldest due date first. The commitments made within another one
are taken out of it, so that a call and its volume are not counted twice.
-}
schedule :: State -> Schedule
schedule s =
    Schedule
        { rows = sortOn (\row -> (row.due, row.commitment)) (concatMap snd entered <> concatMap snd created)
        , problems = nub (termProblems <> failed <> concatMap fst entered <> concatMap fst created <> unknown)
        }
  where
    l = links s
    (termProblems, outcome) = outcomes s l
    additionsTo = Map.fromListWith (+) [(a.to, a.amount) | a <- outcome.additions]
    instalmentsOf = Map.fromListWith (<>) [(i.of_, [i]) | i <- outcome.instalments]
    createdIds = Map.fromList [(c.uuid, c) | c <- outcome.created]
    (failed, entered) = partitionEithers (map enteredRows (Map.elems s.commitments))
    created = map createdRow outcome.created
    unknown =
        [ Missing (TType TType.Commitment) u
        | u <- l.fulfilled
        , u `Map.notMember` s.commitments
        , u `Map.notMember` createdIds
        ]

    enteredRows :: Commitment -> Either Problem ([Problem], [Row])
    enteredRows c = do
        quantity <- promised s c
        within <- sum <$> traverse (promised s) (l.madeWithin c.uuid)
        done <- fulfilledOf s l c.uuid
        let row day amount origin =
                Row{due = day, provider = c.provider, receiver = c.receiver, resourceType = counted c.flow, amount, settled = 0, commitment = c.uuid, origin}
            byTerms = [row i.due i.amount (ByTerm i) | i <- sortOn (.due) (Map.findWithDefault [] c.uuid instalmentsOf)]
            rest = quantity + Map.findWithDefault 0 c.uuid additionsTo - sum (map (.amount) byTerms) - within
            (excess, rows) = settle done (sortOn (.due) (byTerms <> [row (dayOf c.when) rest OnItsDate | rest > 0]))
        pure ([Overdrawn c.uuid (negate rest) | rest < 0] <> [Overfulfilled c.uuid excess | excess > 0], rows)

    -- like an entered commitment, one whose fulfilment cannot be computed gives a problem and no row
    createdRow :: Created -> ([Problem], [Row])
    createdRow c = case fulfilledOf s l c.uuid of
        Left problem -> ([problem], [])
        Right done -> ([Overfulfilled c.uuid (done - c.amount) | done > c.amount], [row (min done c.amount)])
      where
        row settled =
            Row{due = c.due, provider = c.provider, receiver = c.receiver, resourceType = c.resourceType, amount = c.amount, settled, commitment = c.uuid, origin = CreatedBy c.term c.source}

-- | Settle the oldest due date first; what is left over exceeds what was promised.
settle :: Rational -> [Row] -> (Rational, [Row])
settle = mapAccumL (\left row -> let paid = min left row.amount in (left - paid, row{settled = paid}))

{- | What one payment term has made due in a contract, counted in one
resource type, and what it was to make due of it.
-}
data Progress = Progress
    { term :: UUID
    , ratio :: Rational
    , planned :: Rational
    -- ^ What it was to make due: for a term fired by an event, its share of what the commitments of the contract promise in that resource type, a call counted in its volume.
    , made :: Rational
    -- ^ What it made due so far, before what terms add to the price.
    , due :: Rational
    -- ^ What its instalments ask for: with what terms add to the price when the term counts them.
    , paid :: Rational
    , nextDue :: Maybe Day
    -- ^ The day of its oldest instalment not settled in full.
    }
    deriving (Eq, Show)

{- | The payment terms that can apply to a contract, each with what it made
due of the commitments of that contract counted in that resource type. A
term fired by an event says nothing of what it will schedule before the
event is there: what is planned is read from what the contract promises in
the resource type its reader names, the currency it is paid in.
-}
progress :: State -> Contract -> UUID -> Either Problem ([Problem], [Progress])
progress s contract resourceType = do
    terms <- termsOver s (Just contract)
    promise <- sum <$> traverse (promised s) [c | c <- Map.elems s.commitments, isNothing c.within, counted c.flow == resourceType, (fmap (.uuid) <$> contractOf s c) == Right (Just contract.uuid)]
    (book.problems,) <$> traverse (followed promise) [(term, part) | term <- terms, Schedules part <- [term.effect]]
  where
    book = schedule s
    followed promise (term, part) = do
        -- the rows of the contract as the schedule gives them for it: both views name the same instalments
        let rows = [(row, i) | row <- book.rows, ByTerm i <- [row.origin], i.term == term.uuid, row.resourceType == resourceType, contractOfRow s row == Just contract.uuid]
            made = sum [i.before | (_, i) <- rows]
        planned <- case term.trigger of
            -- fired when a commitment is agreed, it has made all it was to make
            WhenCommitted _ -> Right made
            WhenFulfilled _ -> rounded term part.share (part.share.ratio * promise)
        pure
            Progress
                { term = term.uuid
                , ratio = part.share.ratio
                , planned
                , made
                , due = sum [row.amount | (row, _) <- rows]
                , paid = sum [row.settled | (row, _) <- rows]
                , nextDue = listToMaybe [row.due | (row, _) <- rows, row.settled < row.amount]
                }
