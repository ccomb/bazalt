{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE OverloadedRecordDot #-}

-- | What falls due for one agent: the schedule as that agent sees it.
module Rea.Due (
    Way (..),
    Line (..),
    seenBy,
    Total (..),
    totals,
) where

import Data.Map.Strict qualified as Map
import Data.Time.Calendar (Day)
import Data.UUID (UUID)
import Rea.Schedule (Row)
import Rea.Schedule qualified as Schedule (Row (..))

-- | Whether an agent provides what falls due, or receives it.
data Way = Provides | Receives
    deriving (Eq, Ord, Show)

-- | What falls due for one agent on a day, in one resource type and one way.
data Line = Line
    { due :: Day
    , resourceType :: UUID
    , way :: Way
    , amount :: Rational
    , settled :: Rational
    }
    deriving (Eq, Show)

{- | The rows of a schedule as one agent sees them: what it provides and what
it receives, added up per day and per resource type, oldest first.
-}
seenBy :: UUID -> [Row] -> [Line]
seenBy agent rows =
    [ Line{due, resourceType, way, amount, settled}
    | ((due, resourceType, way), (amount, settled)) <- Map.toList (Map.fromListWith add (concatMap sides rows))
    ]
  where
    sides row = [((row.due, row.resourceType, way), (row.amount, row.settled)) | way <- [Provides | row.provider == agent] <> [Receives | row.receiver == agent]]

add :: (Rational, Rational) -> (Rational, Rational) -> (Rational, Rational)
add (a, b) (c, d) = (a + c, b + d)

-- | What rows add up to between two agents, in one resource type, all due dates together.
data Total = Total
    { provider :: UUID
    , receiver :: UUID
    , resourceType :: UUID
    , amount :: Rational
    , settled :: Rational
    , net :: Rational
    -- ^ What is left of it once what the receiver still owes the provider in the same rows is taken off.
    }
    deriving (Eq, Show)

{- | The rows added up for each provider, receiver and resource type: what an
invoice asks for in all, where its lines give one row each. The net sets a
credit note against its invoice: an invoice of 410.40 with a credit note of
43.20 leaves 367.20 to pay, and nothing once 367.20 is paid.
-}
totals :: [Row] -> [Total]
totals rows =
    [ Total{provider, receiver, resourceType, amount, settled, net = amount - settled - maybe 0 (uncurry (-)) (Map.lookup (receiver, provider, resourceType) summed)}
    | ((provider, receiver, resourceType), (amount, settled)) <- Map.toList summed
    ]
  where
    summed = Map.fromListWith add [((row.provider, row.receiver, row.resourceType), (row.amount, row.settled)) | row <- rows]
