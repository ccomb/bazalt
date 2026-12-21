{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE OverloadedRecordDot #-}

{- | What falls due, day by day: the commitments entered and those created
by terms, with what already fulfils them (ADR 0023).
-}
module Rea.Schedule (
    Row (..),
    Origin (..),
    Schedule (..),
    schedule,
    gatheredBy,
    contractOfRow,
) where

import Commitment.Commitment (Commitment (..))
import Contract.Contract (Contract (uuid))
import Data.Either (partitionEithers)
import Data.List (mapAccumL, nub, sortOn)
import Data.Map.Strict qualified as Map
import Data.Time.Calendar (Day)
import Data.UUID (UUID)
import Rea.Calendar (dayOf)
import Rea.Exchange (Links (..), contractOf, counted, fulfilledOf, links, promised)
import Rea.Problem (Problem (..))
import Rea.State (State (..))
import Rea.Terms (Addition (..), Created (..), Instalment (..), Outcome (..), Source (..), outcomes)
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
    = -- | that term gave this part of an entered commitment its due date
      ByTerm UUID Source
    | -- | what no term gave a due date to falls due on the commitment's own date
      OnItsDate
    | -- | a commitment created by that term
      CreatedBy UUID Source
    deriving (Eq, Show)

{- | What puts a row in a group such as an invoice: what fired the term that
made it, or the commitment itself for what no term dated. An instalment thus
follows the call whose delivery fired it, not the money owed for the whole
volume, which several calls share.
-}
gatheredBy :: Row -> [UUID]
gatheredBy row = case row.origin of
    ByTerm _ source -> fired source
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
        ByTerm _ source -> committed source
        OnItsDate -> row.commitment
        CreatedBy _ source -> committed source
    committed source = case source of
        Agreed commitment -> commitment
        Fulfilling _ commitment -> commitment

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
            byTerms = [row i.due i.amount (ByTerm i.term i.source) | i <- sortOn (.due) (Map.findWithDefault [] c.uuid instalmentsOf)]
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
