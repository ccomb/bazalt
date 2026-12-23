{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}

{- | What the terms of contract types do when something happens in an
exchange (ADR 0023): add to a price, give a due date, create a commitment.
Nothing here is written to the journal: it is computed again at each replay.
-}
module Rea.Terms (
    Source (..),
    followedFrom,
    Addition (..),
    Instalment (..),
    Created (..),
    Outcome (..),
    outcomes,
    outcomesWithDoubts,
    addedTo,
    createdFrom,
    readFrom,
    termsOver,
    rounded,
) where

import Commitment.Commitment (Commitment (..))
import Commitment.Fulfilment (Fulfilment (..))
import Contract.Contract (Contract (..))
import ContractType.ContractType (ContractType (..))
import ContractType.Term (Amount (..), Base (..), Creation (..), Effect (..), Party (..), Reach (..), Share (..), Term (..), Trigger (..))
import Control.Monad (unless)
import Data.Bifunctor (first)
import Data.Containers.ListUtils (nubOrd)
import Data.Either (partitionEithers)
import Data.Foldable (toList)
import Data.List (nub)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe, mapMaybe)
import Data.Set qualified as Set
import Data.Time.Calendar (Day)
import Data.Time.Clock.POSIX (POSIXTime)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Data.UUID.V5 qualified as V5
import Event.Event (Event (..))
import Expression.Unary (Way (Nearest))
import Hierarchy.Type qualified as HType
import Rea.Calendar (dayOf, dueDay)
import Rea.Equivalence (convert)
import Rea.Eval (roundedTo)
import Rea.Exchange (Links (..), Return (..), contractOf, counted, inReturn, lookupEvent, partOf, returnedBy)
import Rea.Hierarchy (lineage)
import Rea.Problem (Problem (..))
import Rea.Scope (member)
import Rea.State (FulfilmentKey (..), State (..))
import Rea.Status (needs)
import Type (Type (..))
import Typed.Type qualified as TType

-- | What fired a term: a commitment being agreed, or an event fulfilling a commitment.
data Source
    = Agreed UUID
    | Fulfilling UUID UUID
    deriving (Eq, Ord, Show)

-- | The commitment whose contract follows what a term made: the one agreed, or the one the event fulfils.
followedFrom :: Source -> UUID
followedFrom = \case
    Agreed commitment -> commitment
    Fulfilling _ commitment -> commitment

-- | An amount added to what a commitment promises: a tax invoiced with the goods.
data Addition = Addition
    { to :: UUID
    , amount :: Rational
    , source :: Source
    }
    deriving (Eq, Show)

-- | A part of a commitment that falls due on a day.
data Instalment = Instalment
    { of_ :: UUID
    , amount :: Rational
    , before :: Rational
    -- ^ The same part of the value before what terms add to the price: an instalment before tax.
    , due :: Day
    , term :: UUID
    , source :: Source
    }
    deriving (Eq, Show)

-- | A commitment created by a term. Its identifier is always the same for the same term and source.
data Created = Created
    { uuid :: UUID
    , type_ :: UUID
    , provider :: UUID
    , receiver :: UUID
    , resourceType :: UUID
    , amount :: Rational
    , due :: Day
    , arisen :: Day
    -- ^ The day of what fired the term: the period the commitment belongs to.
    , term :: UUID
    , source :: Source
    }
    deriving (Eq, Show)

data Outcome = Outcome
    { additions :: [Addition]
    , instalments :: [Instalment]
    , created :: [Created]
    }
    deriving (Eq, Show)

instance Semigroup Outcome where
    a <> b = Outcome (a.additions <> b.additions) (a.instalments <> b.instalments) (a.created <> b.created)

instance Monoid Outcome where
    mempty = Outcome [] [] []

-- | Something that happened in an exchange, with what is promised in return for it.
data Happening = Happening
    { source :: Source
    , at :: POSIXTime
    , provider :: UUID
    , receiver :: UUID
    , owed :: Commitment
    , value :: Rational
    }

{- | What every term does over the whole journal, and what could not be
computed, each problem said once.
-}
outcomes :: State -> Links -> ([Problem], Outcome)
outcomes s = first nub . foldMap (either unread id) . happenings s

{- | The same, with only the problems that leave a price in doubt: those of
a happening that could not be read at all, whose terms may add to a price.
A term that fails alone takes nothing away from a price.
-}
outcomesWithDoubts :: State -> Links -> ([Problem], Outcome)
outcomesWithDoubts s = first nub . foldMap (either unread (first (const []))) . happenings s

-- | A happening that cannot be read gives its problem and nothing else.
unread :: Problem -> ([Problem], Outcome)
unread problem = ([problem], mempty)

{- | What the terms add to the price one commitment promises: the same as
the additions to it among 'outcomes', read from the happenings that can add
to it only, not from the whole journal. A term adds to what is given in
return for the commitment that fires it: so only the commitments that one is
the return of, and what fulfils them, are read.
-}
addedTo :: State -> Links -> Commitment -> Rational
addedTo s l c = sum [a.amount | a <- (snd (foldMap (either unread id) (happeningsOf s l paid (concatMap (l.fulfilling . (.uuid)) paid)))).additions, a.to == c.uuid]
  where
    paid = returnedBy s l c

{- | The commitments the terms create from one thing that fires them: the same
as those among 'outcomes', read from that happening only, which is what an
identifier of theirs always comes from.
-}
createdFrom :: State -> Links -> Source -> [Created]
createdFrom s l source = (snd (foldMap (either unread id) (uncurry (happeningsOf s l) fired))).created
  where
    fired = case source of
        Agreed c -> (toList (Map.lookup c s.commitments), [])
        Fulfilling e c -> ([], toList (Map.lookup (FulfilmentKey e c) s.fulfilments))

{- | The events, the commitments and the contracts that 'createdFrom' reads for
one source: what fired the terms, and every commitment 'inReturn' and
'contractOf' can go through from there, with their contracts.
-}
readFrom :: State -> Links -> Source -> [UUID]
readFrom s l source = [e | Fulfilling e _ <- [source]] <> go Set.empty [followedFrom source]
  where
    go seen = \case
        [] -> Set.toList seen
        u : rest
            | u `Set.member` seen -> go seen rest
            | otherwise -> go (Set.insert u seen) (needs s u <> map (.uuid) (l.givenFor u) <> rest)

-- | What the terms do with each thing that fires them: a commitment agreed, a commitment fulfilled.
happenings :: State -> Links -> [Either Problem ([Problem], Outcome)]
happenings s l = happeningsOf s l (Map.elems s.commitments) (Map.elems s.fulfilments)

-- | The same for those commitments agreed and those fulfilments only.
happeningsOf :: State -> Links -> [Commitment] -> [Fulfilment] -> [Either Problem ([Problem], Outcome)]
happeningsOf s l agreements fulfilments = map agreed agreements <> map fulfilled fulfilments
  where
    agreed c = do
        terms <- firing s c c.agreed $ \case
            WhenCommitted scope -> member s (TType TType.Commitment) c.uuid scope
            WhenFulfilled _ -> False
        whenAny terms $ do
            back <- inReturn s l c
            apply s Happening{source = Agreed c.uuid, at = c.agreed, provider = c.provider, receiver = c.receiver, owed = back.owed, value = back.worth} terms
    fulfilled :: Fulfilment -> Either Problem ([Problem], Outcome)
    fulfilled f = case Map.lookup f.commitment s.commitments of
        -- a commitment created by a term fires no term; one that exists nowhere is the schedule's to report
        Nothing -> Right mempty
        Just c -> do
            e <- lookupEvent s f.event
            terms <- firing s c e.when $ \case
                WhenFulfilled scope -> member s (TType TType.Event) e.uuid scope
                WhenCommitted _ -> False
            whenAny terms $ do
                back <- inReturn s l c
                part <- partOf s c f.qty
                apply s Happening{source = Fulfilling e.uuid c.uuid, at = e.when, provider = e.provider, receiver = e.receiver, owed = back.owed, value = back.worth * part} terms
    -- what is promised in return is only needed, and only an error when missing, if a term fires
    whenAny terms run = if null terms then Right mempty else run

{- | The terms a happening on that commitment fires on that date: those of
the type of its contract and of the types above it, and those of the types
that reach every exchange.
-}
firing :: State -> Commitment -> POSIXTime -> (Trigger -> Bool) -> Either Problem [Term]
firing s c date fires = do
    terms <- termsOver s =<< contractOf s c
    pure [term | term <- terms, fires term.trigger, term.since <= date, maybe True (date <) term.ended]

{- | The terms that can apply to the commitments of a contract, or to those
in no contract: those of its type and of the types above it, and those of the
types that reach every exchange.
-}
termsOver :: State -> Maybe Contract -> Either Problem [Term]
termsOver s contract = do
    own <- maybe (Right []) (known . (.type_)) contract
    let everywhere = [t.uuid | t <- Map.elems s.contractTypes, t.reach == EveryExchange]
    pure (concatMap (.terms) (mapMaybe (`Map.lookup` s.contractTypes) (nubOrd (own <> everywhere))))
  where
    known u = do
        unless (u `Map.member` s.contractTypes) (Left (Missing (HType HType.ContractType) u))
        pure (lineage s u)

{- | What the terms fired by a happening do. What they add to the price
comes first and as a whole, since other terms count it. Each of the other
terms then stands alone: one that cannot be computed, such as a tax that lacks
the rate of its day, gives its problem and takes nothing away from the others.
-}
apply :: State -> Happening -> [Term] -> Either Problem ([Problem], Outcome)
apply s h terms = do
    additions <- concat <$> traverse addition terms
    let withAdditions = h.value + sum (map (.amount) additions)
        base = \case
            BeforeAdditions -> h.value
            WithAdditions -> withAdditions
    pure (mconcat . (Outcome additions [] [] :) <$> partitionEithers (map (other base) terms))
  where
    day = dayOf h.at
    unit = counted h.owed.flow
    addition term = case term.effect of
        AddsToPrice share -> do
            amount <- rounded term share (h.value * share.ratio)
            pure [Addition{to = h.owed.uuid, amount, source = h.source}]
        Schedules _ -> Right []
        Creates _ -> Right []
    other base term = case term.effect of
        AddsToPrice _ -> Right mempty
        Schedules part -> do
            amount <- rounded term part.share (portion base part)
            before <- rounded term part.share (h.value * part.share.ratio)
            pure mempty{instalments = [Instalment{of_ = h.owed.uuid, amount, before, due = dueDay part.due day, term = term.uuid, source = h.source}]}
        Creates creation | not (all (\agent -> member s (TType TType.Agent) agent creation.among) (taken creation)) -> Right mempty
        Creates creation -> do
            let resourceType = fromMaybe unit creation.expressedIn
            converted <- convert s day unit resourceType (portion base creation.amount)
            amount <- rounded term creation.amount.share converted
            pure
                mempty
                    { created =
                        [ Created
                            { uuid = createdId term h.source
                            , type_ = creation.type_
                            , provider = party creation.provider
                            , receiver = party creation.receiver
                            , resourceType
                            , amount
                            , due = dueDay creation.amount.due day
                            , arisen = day
                            , term = term.uuid
                            , source = h.source
                            }
                        ]
                    }
    portion :: (Base -> Rational) -> Amount -> Rational
    portion base part = base part.base * part.share.ratio
    party = \case
        TriggerProvider -> h.provider
        TriggerReceiver -> h.receiver
        Named agent -> agent
    -- the parties a creation takes from what fired its term: a named one is there whoever fires it
    taken creation = concatMap fromTrigger [creation.provider, creation.receiver]
    fromTrigger = \case
        TriggerProvider -> [h.provider]
        TriggerReceiver -> [h.receiver]
        Named _ -> []

-- | A quantity rounded to the step of a share, a half going away from zero.
rounded :: Term -> Share -> Rational -> Either Problem Rational
rounded term share = maybe (Left (NoRoundingStep term.uuid)) Right . roundedTo Nearest share.roundTo

createdId :: Term -> Source -> UUID
createdId term =
    V5.generateNamed term.uuid . map (fromIntegral . fromEnum) . \case
        Agreed c -> "agreed " <> UUID.toString c
        Fulfilling e c -> "fulfilling " <> UUID.toString e <> " " <> UUID.toString c
