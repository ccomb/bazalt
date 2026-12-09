{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE OverloadedRecordDot #-}

-- | What falls due for one agent: the schedule as that agent sees it.
module Rea.Due (
    Way (..),
    Line (..),
    seenBy,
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
    add (a, b) (c, d) = (a + c, b + d)
