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
    inStock,
    countedIn,
    turned,
    Moved (..),
    movedBetween,
    movedOfEach,
    unlisted,
    Sale (..),
    classOf,
    stockedBy,
    stockedWithin,
    unitOf,
) where

import Configuration.Table (Counted (..))
import Data.Containers.ListUtils (nubOrd)
import Data.Either (partitionEithers)
import Data.List (elemIndex, sort, sortOn)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (listToMaybe, mapMaybe)
import Data.Time.Calendar (Day)
import Data.UUID (UUID)
import Event.Event (Event (..))
import EventType.EventType (EventType (..), Transfer (..))
import Flow (Flow (..))
import Group.Group (Group (..))
import Rea.Calendar (dayOf)
import Rea.Equivalence (convert)
import Rea.Exchange (lookupEventType, moved)
import Rea.Hierarchy (heldOn, isAscendantOf, lineage, namedTogether, within)
import Rea.Problem (Problem (..))
import Rea.State (State (..))
import Resource.Resource (Resource (..))
import ResourceType.ResourceType (ResourceType (..))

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

{- | Whether what is counted is within that item on that day: a lot is kept
for what it is in as for what its resource type is in.
-}
stockedWithin :: Day -> State -> Stocked -> UUID -> Bool
stockedWithin day s stocked above = any (\item -> within day s item above) $ case stocked of
    Lot resource resourceType -> [resource, resourceType]
    Kind resourceType -> [resourceType]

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

-- | Whether an agent owns or holds something of what is counted.
inStock :: Balance -> Bool
inStock balance = balance.rights /= 0 || balance.control /= 0

{- | A quantity of what is stocked, counted in another resource type through
the equivalences of a day: kilos into pallets. With rounding, a started unit
counts as a whole one, below zero as above.
-}
turned :: State -> Day -> Counted -> Stocked -> Rational -> Either Problem Rational
turned s day to what = fmap rounded . convert s day (unitOf what) to.unit
  where
    rounded quantity = if to.roundUp then signum quantity * fromInteger (ceiling (abs quantity)) else quantity

-- | A balance counted in another resource type: what is owned and what is held, each as 'turned' gives it.
countedIn :: State -> Day -> Counted -> Stocked -> Balance -> Either Problem Balance
countedIn s day to what balance = Balance <$> turned s day to what balance.rights <*> turned s day to what balance.control

-- | The balances of every agent, per thing counted.
balances :: State -> ([Problem], Map (UUID, Stocked) Balance)
balances s = Map.fromListWith (<>) . concat <$> partitionEithers (map movement (Map.elems s.events))
  where
    movement :: Event -> Either Problem [((UUID, Stocked), Balance)]
    movement e = do
        kind <- lookupEventType s e.type_
        quantity <- moved s e
        let stocked = stockedBy e.flow
            handed q = case kind.transfers of
                Rights -> Balance q 0
                RightsBack -> Balance q 0
                Control -> Balance 0 q
        pure [((e.provider, stocked), handed (negate quantity)), ((e.receiver, stocked), handed quantity)]

-- | What an agent received and what it handed over, each added up on its own.
data Moved = Moved
    { received :: Rational
    , provided :: Rational
    }
    deriving (Eq, Show)

instance Semigroup Moved where
    a <> b = Moved (a.received + b.received) (a.provided + b.provided)

{- | The rights each agent received and handed over from a day through
another, per resource type. Where a balance only keeps the difference, this
keeps both sides: an association that received 440 € of fees and paid 90 €
of rent owns 350 € more, and received 440 €. An event that hands rights back
counts like any other, for the agent that hands them back and the one that
gets them. Events that move the thing itself, not the rights, are left out.
-}
movedBetween :: State -> Day -> Day -> ([Problem], Map (UUID, UUID) Moved)
movedBetween s from through = Map.mapKeysWith (<>) (fmap unitOf) <$> movedOfEach s from through

{- | The same, with each resource followed on its own apart from the others
of its type: what came in and what went out of one lot.
-}
movedOfEach :: State -> Day -> Day -> ([Problem], Map (UUID, Stocked) Moved)
movedOfEach s from through = Map.fromListWith (<>) . concat <$> partitionEithers [movement e | e <- Map.elems s.events, dayOf e.when >= from, dayOf e.when <= through]
  where
    movement :: Event -> Either Problem [((UUID, Stocked), Moved)]
    movement e = do
        kind <- lookupEventType s e.type_
        quantity <- moved s e
        let unit = stockedBy e.flow
            both = [((e.receiver, unit), Moved quantity 0), ((e.provider, unit), Moved 0 quantity)]
        pure $ case kind.transfers of
            Rights -> both
            RightsBack -> both
            Control -> []

{- | What an agent received with its rights from a provider that no group of
a group type names with it on the day of the event: a purchase no approval
covers. A lot is named by itself, or by the type the event moved it under
and the types above. An event that hands rights back is not looked at.
-}
unlisted :: State -> UUID -> UUID -> ([Problem], [(Event, Stocked)])
unlisted s kind agent = concat <$> partitionEithers [received e | e <- Map.elems s.events, e.receiver == agent]
  where
    received :: Event -> Either Problem [(Event, Stocked)]
    received e = do
        event <- lookupEventType s e.type_
        let what = stockedBy e.flow
            named = case what of
                Lot resource unit -> resource : lineage s unit
                Kind unit -> lineage s unit
            apart = not (namedTogether (dayOf e.when) s kind (lineage s e.provider) named)
        pure $ case event.transfers of
            Rights -> [(e, what) | apart]
            RightsBack -> []
            Control -> []

-- | A sale whose event type a table is asked for: the type above the classes, and who hands what to whom, on which day.
data Sale = Sale
    { above :: UUID
    , provider :: UUID
    , receiver :: UUID
    , what :: Stocked
    , on :: Day
    }

{- | The event type a sale of a lot is of, as a table says it: a table of
taxes that reads where the goods are kept and where the buyer is. A row is a
group of the table's type. It fits when, on the day, it holds something
that names the lot (the lot, its type or a type above), something that
names the receiver and something that names each keeper of the lot: the
agent, a type above it, a group it is in. A keeper held some of the lot at
the end of the day before without owning any of it, as a warehouse does,
or is the seller itself; a buyer that took delivery of a part owns it and
is no keeper, and the receiver is never one. A lot is the same lot
whatever the type it was entered again under. Of the rows that fit, those
that name the lot most closely decide, an article before its family, and
give the one event type they hold below the type given. Nothing is
guessed: no lot, no keeper, no row or two answers are each a problem.
-}
classOf :: State -> UUID -> Sale -> Either Problem UUID
classOf s table sale = case sale.what of
    Kind unit -> Left (ClassOfNoLot unit)
    Lot resource unit -> do
        kind <- lookupEventType s sale.above
        case kind.transfers of
            Rights -> Right ()
            RightsBack -> Left (ClassOfNoSale sale.above)
            Control -> Left (ClassOfNoSale sale.above)
        held <- case balances s{events = Map.filter (\e -> ofLot resource (stockedBy e.flow) && dayOf e.when < sale.on) s.events} of
            ([], each) -> Right (Map.toList (Map.mapKeysWith (<>) fst each))
            (problem : _, _) -> Left problem
        let keepers = [agent | (agent, balance) <- held, balance.control > 0, agent /= sale.receiver, balance.rights <= 0 || agent == sale.provider]
            fitting row = do
                let names = heldOn sale.on s row.uuid
                near <- listToMaybe (sort (mapMaybe (`elemIndex` (resource : lineage s unit)) names))
                if all (\agent -> any (within sale.on s agent) names) (sale.receiver : keepers)
                    then Just (near, row.uuid, [t | t <- names, t /= sale.above, t `Map.member` s.eventTypes, isAscendantOf s t sale.above])
                    else Nothing
            fits = sortOn (\(near, _, _) -> near) (mapMaybe fitting [row | row <- Map.elems s.groups, isAscendantOf s row.type_ table])
        if null keepers then Left (KeptByNoOne resource sale.on) else Right ()
        nearest <- case fits of
            [] -> Left (NoRowFits table resource sale.receiver keepers sale.on)
            (near, _, _) : _ -> traverse (\(_, row, classes) -> case classes of [one] -> Right one; _ -> Left (RowWithoutClass row sale.above)) (takeWhile (\(n, _, _) -> n == near) fits)
        case nubOrd nearest of
            [one] -> Right one
            several -> Left (SeveralRowsFit table resource several)
  where
    ofLot resource = \case
        Lot u _ -> u == resource
        Kind _ -> False
