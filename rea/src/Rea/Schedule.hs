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
) where

import Commitment.Commitment (Commitment (..))
import Commitment.Fulfilment (Fulfilment (..))
import Data.Either (partitionEithers)
import Data.List (mapAccumL, nub, sortOn)
import Data.Map.Strict qualified as Map
import Data.Time.Calendar (Day)
import Data.UUID (UUID)
import Rea.Calendar (dayOf)
import Rea.Exchange (Links (..), counted, links, lookupEvent, promised)
import Rea.Problem (Problem (..))
import Rea.State (State (..))
import Rea.Terms (Addition (..), Created (..), Instalment (..), Outcome (..), Source, outcomes)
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
    = -- | a term gave this part of an entered commitment its due date
      ByTerm Source
    | -- | what no term gave a due date to falls due on the commitment's own date
      OnItsDate
    | -- | a commitment created by that term
      CreatedBy UUID Source
    deriving (Eq, Show)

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
        { rows = sortOn (\row -> (row.due, row.commitment)) (concatMap snd entered <> map snd created)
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
        | u <- Map.keys l.fulfilling
        , u `Map.notMember` s.commitments
        , u `Map.notMember` createdIds
        ]

    -- what was fulfilled of a commitment, each fulfilment by an event of the journal
    fulfilled :: UUID -> Either Problem Rational
    fulfilled u = sum <$> traverse (\f -> f.qty <$ lookupEvent s f.event) (Map.findWithDefault [] u l.fulfilling)

    enteredRows :: Commitment -> Either Problem ([Problem], [Row])
    enteredRows c = do
        quantity <- promised s c
        within <- sum <$> traverse (promised s) (Map.findWithDefault [] c.uuid l.madeWithin)
        done <- fulfilled c.uuid
        let row day amount origin =
                Row{due = day, provider = c.provider, receiver = c.receiver, resourceType = counted c.flow, amount, settled = 0, commitment = c.uuid, origin}
            byTerms = [row i.due i.amount (ByTerm i.source) | i <- sortOn (.due) (Map.findWithDefault [] c.uuid instalmentsOf)]
            rest = quantity + Map.findWithDefault 0 c.uuid additionsTo - sum (map (.amount) byTerms) - within
            (excess, rows) = settle done (sortOn (.due) (byTerms <> [row (dayOf c.when) rest OnItsDate | rest > 0]))
        pure ([Overdrawn c.uuid (negate rest) | rest < 0] <> [Overfulfilled c.uuid excess | excess > 0], rows)

    createdRow :: Created -> ([Problem], Row)
    createdRow c = case fulfilled c.uuid of
        Left problem -> ([problem], row 0)
        Right done -> ([Overfulfilled c.uuid (done - c.amount) | done > c.amount], row (min done c.amount))
      where
        row settled =
            Row{due = c.due, provider = c.provider, receiver = c.receiver, resourceType = c.resourceType, amount = c.amount, settled, commitment = c.uuid, origin = CreatedBy c.term c.source}

-- | Settle the oldest due date first; what is left over exceeds what was promised.
settle :: Rational -> [Row] -> (Rational, [Row])
settle = mapAccumL (\left row -> let paid = min left row.amount in (left - paid, row{settled = paid}))
