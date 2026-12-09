{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}

{- | A process seen as a deal (ADR 0025): what came in and went out, what
each piece is worth, the cost per unit and the margin. And the split of a
shared cost between processes.
-}
module Rea.Process (
    Piece (..),
    Summary (..),
    Sold (..),
    Margin (..),
    summary,
    Key (..),
    At (..),
    split,
) where

import Control.Monad (unless)
import Data.Containers.ListUtils (nubOrd)
import Data.Map.Strict qualified as Map
import Data.Time.Calendar (Day)
import Data.UUID (UUID)
import Event.Event (Event (..))
import Process.Reconcile (Reconciliation (..))
import Rea.Balance (Balance (..), Stocked (..), balances, stockedBy, unitOf)
import Rea.Calendar (dayOf)
import Rea.Equivalence (convert)
import Rea.Exchange (links, lookupEvent, moved, valueOf)
import Rea.Past (asOf)
import Rea.Problem (Problem (..))
import Rea.State (State (..))

-- | The part of an event that a process takes, and what it is worth.
data Piece = Piece
    { event :: UUID
    , on :: Day
    , stocked :: Stocked
    , quantity :: Rational
    , value :: Rational
    }
    deriving (Eq, Show)

data Summary = Summary
    { received :: [Piece]
    , provided :: [Piece]
    , cost :: Rational
    -- ^ What everything received is worth.
    , revenue :: Rational
    -- ^ What everything provided is worth.
    , sold :: Sold
    }
    deriving (Eq, Show)

data Sold
    = NothingProvided
    | -- | several different things went out: the cost cannot be spread over one of them
      SeveralProvided [Stocked]
    | -- | what went out never came in through this process
      NeverReceived Stocked
    | Sold Margin
    deriving (Eq, Show)

data Margin = Margin
    { stocked :: Stocked
    , bought :: Rational
    , unitCost :: Rational
    , quantity :: Rational
    , costOfSold :: Rational
    , margin :: Rational
    }
    deriving (Eq, Show)

{- | A process for an agent, in a currency. Each piece is worth what is
promised in return for it, before the additions of terms, turned into the
currency at the rate of the day of its event.
-}
summary :: State -> UUID -> UUID -> UUID -> Either Problem Summary
summary s agent currency process = do
    pieces <- traverse piece [r | r <- Map.elems s.reconciliations, r.process == process]
    let received = [p | (e, p) <- pieces, e.receiver == agent]
        provided = [p | (e, p) <- pieces, e.provider == agent]
        cost = sum (map (.value) received)
        revenue = sum (map (.value) provided)
    pure Summary{received, provided, cost, revenue, sold = trade received provided cost revenue}
  where
    l = links s
    piece r = do
        e <- lookupEvent s r.event
        whole <- moved s e
        unless (whole /= 0) (Left (MovedNothing e.uuid))
        let day = dayOf e.when
        parts <- valueOf s l e >>= traverse (\(unit, amount) -> convert s day unit currency amount)
        pure (e, Piece{event = e.uuid, on = day, stocked = stockedBy e.flow, quantity = r.qty, value = sum parts * r.qty / whole})

trade :: [Piece] -> [Piece] -> Rational -> Rational -> Sold
trade received provided cost revenue = case nubOrd (map (.stocked) provided) of
    [] -> NothingProvided
    [stocked] -> case sum [p.quantity | p <- received, p.stocked == stocked] of
        0 -> NeverReceived stocked
        bought ->
            let quantity = sum (map (.quantity) provided)
                unitCost = cost / bought
                costOfSold = quantity * unitCost
             in Sold Margin{stocked, bought, unitCost, quantity, costOfSold, margin = revenue - costOfSold}
    several -> SeveralProvided several

-- | What a shared cost is split by: what an agent holds of each process's lots.
data Key = Key
    { holder :: UUID
    , unit :: UUID
    -- ^ The resource type the lots are counted in: kilos, pallets.
    , roundedUp :: Bool
    -- ^ Count each lot in whole units: a started pallet is a pallet.
    , at :: At
    }
    deriving (Eq, Show)

data At
    = OnDay Day
    | -- | the highest count of each lot between two days, both included
      PeakBetween Day Day
    deriving (Eq, Show)

{- | The reconciliations that split an event between the processes, each
for the share of the key its lots weigh. The lots of a process are the
resources of the events already reconciled with it.
-}
split :: State -> Key -> UUID -> Either Problem [Reconciliation]
split s key eventId = do
    e <- lookupEvent s eventId
    whole <- moved s e
    lotsOf <- Map.fromListWith (\new old -> nubOrd (old <> new)) . concat <$> traverse lots (Map.elems s.reconciliations)
    stocks <- traverse stockOn days
    weights <- traverse (traverse (fmap sum . traverse (weight stocks))) (Map.toList lotsOf)
    let total = sum (map snd weights)
    unless (total /= 0) (Left (NothingHeld key.holder lastDay))
    pure [Reconciliation{qty = whole * w / total, event = eventId, process} | (process, w) <- weights, w > 0]
  where
    (days, lastDay) = case key.at of
        OnDay day -> ([day], day)
        PeakBetween from to -> ([from .. to], to)
    lots r = do
        e <- lookupEvent s r.event
        pure [(r.process, [lot]) | lot <- onlyLot (stockedBy e.flow)]
    onlyLot = \case
        lot@(Lot _ _) -> [lot]
        Kind _ -> []
    stockOn day = case balances (asOf day s) of
        ([], stock) -> Right (day, stock)
        (problem : _, _) -> Left problem
    -- the highest count of a lot over the days of the key
    weight stocks lot = foldr max 0 <$> traverse (count lot) stocks
    count lot (day, stock) = do
        let held = maybe 0 (.control) (Map.lookup (key.holder, lot) stock)
        counted <- convert s day (unitOf lot) key.unit held
        pure (if key.roundedUp then fromInteger (ceiling counted) else counted)
