{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE OverloadedRecordDot #-}

{- | Where an agent stands towards another one, month by month, for the
commitments that terms create (ADR 0024): what it owes a State and what that
State owes it.
-}
module Rea.Position (
    Position (..),
    balance,
    positions,
) where

import Data.Either (lefts)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Time.Calendar.Month (Month)
import Data.UUID (UUID)
import Rea.Calendar (monthOf)
import Rea.Exchange (known, links)
import Rea.Problem (Problem)
import Rea.State (State)
import Rea.Terms (Created (..), Outcome (..), outcomes)
import Type (Type (..))
import Typed.Type qualified as TType

data Position = Position
    { owes :: Rational
    , isOwed :: Rational
    }
    deriving (Eq, Show)

instance Semigroup Position where
    a <> b = Position (a.owes + b.owes) (a.isOwed + b.isOwed)

-- | What the agent is owed less what it owes: below zero when it has to pay.
balance :: Position -> Rational
balance position = position.isOwed - position.owes

{- | What the first agent owes the second and is owed by it, per month and
per resource type. A created commitment belongs to the month of what fired
its term, not to the month it falls due.
-}
positions :: State -> UUID -> UUID -> ([Problem], Map (Month, UUID) Position)
positions s agent other = (lefts (map (known s (TType TType.Agent)) [agent, other]) <> problems, Map.fromListWith (<>) (concatMap side outcome.created))
  where
    (problems, outcome) = outcomes s (links s)
    side c
        | c.provider == agent && c.receiver == other = [(key c, Position c.amount 0)]
        | c.provider == other && c.receiver == agent = [(key c, Position 0 c.amount)]
        | otherwise = []
    key c = (monthOf c.arisen, c.resourceType)
