{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}

{- | What each agent owns and what it holds (ADR 0021): two balances, read
from the events. Nobody is the centre: an agent whose earlier acquisitions
are not in the journal shows a negative balance.
-}
module Rea.Balance (
    Stocked (..),
    Balance (..),
    balances,
    stockedBy,
    unitOf,
) where

import Data.Either (partitionEithers)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.UUID (UUID)
import Event.Event (Event (..))
import EventType.EventType (EventType (..), Transfer (..))
import Flow (Flow (..))
import Hierarchy.Type qualified as HType
import Rea.Exchange (moved)
import Rea.Problem (Problem (..))
import Rea.State (State (..))
import Resource.Resource (Resource (..))
import ResourceType.ResourceType (ResourceType (..))
import Type (Type (..))

-- | What is counted: one resource (a lot), or a resource type with no resource named.
data Stocked
    = -- | a resource, then its type
      Lot UUID UUID
    | Kind UUID
    deriving (Eq, Ord, Show)

-- | The resource type a stock is counted in.
unitOf :: Stocked -> UUID
unitOf = \case
    Lot _ resourceType -> resourceType
    Kind resourceType -> resourceType

stockedBy :: Flow -> Stocked
stockedBy = \case
    ResourceFlow resource -> Lot resource.uuid resource.type_
    ResourceTypeFlow resourceType -> Kind resourceType.uuid

data Balance = Balance
    { rights :: Rational
    -- ^ What the agent owns.
    , control :: Rational
    -- ^ What the agent holds.
    }
    deriving (Eq, Show)

instance Semigroup Balance where
    a <> b = Balance (a.rights + b.rights) (a.control + b.control)

-- | The balances of every agent, per thing counted.
balances :: State -> ([Problem], Map (UUID, Stocked) Balance)
balances s = Map.fromListWith (<>) . concat <$> partitionEithers (map movement (Map.elems s.events))
  where
    movement :: Event -> Either Problem [((UUID, Stocked), Balance)]
    movement e = do
        kind <- maybe (Left (Missing (HType HType.EventType) e.type_)) Right (Map.lookup e.type_ s.eventTypes)
        quantity <- moved s e
        let stocked = stockedBy e.flow
            handed q = case kind.transfers of
                Rights -> Balance q 0
                RightsBack -> Balance q 0
                Control -> Balance 0 q
        pure [((e.provider, stocked), handed (negate quantity)), ((e.receiver, stocked), handed quantity)]
