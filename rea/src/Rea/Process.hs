{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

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
    summaries,
    whyNoMargin,
    Key (..),
    By (..),
    At (..),
    split,
) where

import Commitment.Fulfilment (Fulfilment (..))
import Configuration.Table (Counted (..))
import Control.Monad (unless)
import Data.Bifunctor (bimap, first)
import Data.Containers.ListUtils (nubOrd)
import Data.Either (partitionEithers)
import Data.Foldable (for_, traverse_)
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Time.Calendar (Day)
import Data.UUID (UUID)
import Event.Event (Event (..))
import EventType.EventType (EventType (..), Transfer (..))
import Hierarchy.Type qualified as HType
import Process.Reconcile (Reconciliation (..))
import Rea.Balance (Balance (..), Stocked (..), balances, stockedBy, stockedWithin, turned)
import Rea.Calendar (dayOf)
import Rea.Equivalence (convert)
import Rea.Eval (eval, heldOn)
import Rea.Exchange (Links (..), known, links, lookupEvent, lookupEventType, moved, valueOf)
import Rea.Hierarchy (isAscendantOf)
import Rea.Past (asOf)
import Rea.Problem (Problem (..))
import Rea.State (FieldKey (..), State (..))
import Rea.Terms (Created (..), Outcome (..), outcomes)
import Resource.Resource (Resource (..))
import Type (Type (..))
import Typed.Type qualified as TType
import Value.Value (Value (expr))

-- | The part of an event that a process takes, and what it is worth.
data Piece = Piece
    { event :: UUID
    , on :: Day
    , stocked :: Stocked
    , quantity :: Rational
    , value :: Rational
    }
    deriving (Eq, Show)

{- | A deal for the agent who looks at it. An event whose type hands
rights back (ADR 0027) is neither a purchase nor a sale: it takes away from
one of them.
-}
data Summary = Summary
    { received :: [Piece]
    , givenBack :: [Piece]
    -- ^ What the agent handed back: goods returned to a supplier, a service a credit note takes off.
    , provided :: [Piece]
    , takenBack :: [Piece]
    -- ^ What was handed back to the agent: goods a customer returned, what a credit note it gave takes off.
    , cost :: Rational
    -- ^ What everything received is worth, less what was given back.
    , revenue :: Rational
    -- ^ What everything provided is worth, less what was taken back.
    , sold :: Sold
    }
    deriving (Eq, Show)

data Sold
    = NothingProvided
    | -- | several different things went out: the cost cannot be spread over one of them
      SeveralProvided [Stocked]
    | -- | other lots came in than the one that went out: their cost is not a cost of that one
      OtherLotsReceived [Stocked]
    | -- | what went out never came in through this process, or went back whole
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
currency at the rate of the day of its event. The events of the process the
agent takes no part in, such as a hand-over between a carrier and a warehouse
keeper, are not its pieces.

What the agent gives back to the one it had it from undoes a receipt, it is
not a sale (the book's product return, p. 265): goods sent back to their
supplier, or a service a credit note takes back. It lowers the cost by what
is promised in return for it, and what was bought by its quantity.
-}
summary :: State -> UUID -> UUID -> UUID -> Either Problem Summary
summary s agent currency process = do
    known s (TType TType.Agent) agent
    known s (HType HType.ResourceType) currency
    known s (TType TType.Process) process
    summing s agent currency [r | r <- Map.elems s.reconciliations, r.process == process]

{- | The summary of what a process takes, for an agent and in a currency.
Given the journal, the agent and the currency only, it reads the terms of
the journal once for every process summed up after.
-}
summing :: State -> UUID -> UUID -> [Reconciliation] -> Either Problem Summary
summing s agent currency = \takes -> do
    taken <- traverse (\r -> (r,) <$> lookupEvent s r.event) takes
    pieces <- traverse piece [(r, e) | (r, e) <- taken, agent `elem` [e.provider, e.receiver]]
    let side back end = [p | (e, kind, p) <- pieces, handsBack kind.transfers == back, end e == agent]
        (received, givenBack) = (side False (.receiver), side True (.provider))
        (provided, takenBack) = (side False (.provider), side True (.receiver))
        worth = sum . map (.value)
        cost = worth received - worth givenBack
        revenue = worth provided - worth takenBack
    pure Summary{received, givenBack, provided, takenBack, cost, revenue, sold = trade (kept received givenBack) (kept provided takenBack) cost revenue}
  where
    l = links s
    -- a commitment that a term created has nothing promised in return for it
    created = Set.fromList (map (.uuid) (snd (outcomes s l)).created)
    piece (r, e) = do
        kind <- lookupEventType s e.type_
        whole <- moved s e
        unless (whole /= 0) (Left (MovedNothing e.uuid))
        mapM_ (Left . NoReturn) [f.commitment | f <- l.fulfilledBy e.uuid, f.commitment `Set.member` created]
        let day = dayOf e.when
        parts <- valueOf s l e >>= traverse (\(unit, amount) -> convert s day unit currency amount)
        pure (e, kind, Piece{event = e.uuid, on = day, stocked = stockedBy e.flow, quantity = r.qty, value = sum parts * r.qty / whole})

-- | Whether an event of a type that transfers this undoes an earlier one.
handsBack :: Transfer -> Bool
handsBack = \case
    Rights -> False
    Control -> False
    RightsBack -> True

-- | Why what a process sold has no margin, when it has none.
whyNoMargin :: Sold -> Maybe Text
whyNoMargin = \case
    NothingProvided -> Just "Nothing went out through this process yet, or all of it came back."
    SeveralProvided _ -> Just "Several different things went out through this process: its cost cannot be spread over one of them."
    NeverReceived _ -> Just "What went out through this process never came in through it, or went back whole: there is no cost to set against it."
    OtherLotsReceived _ -> Just "Other lots came in through this process than the one that went out: their cost is not a cost of that one. Follow each lot as a process of its own."
    Sold _ -> Nothing

{- | Every process the agent took part in, each with its summary, and apart
those that cannot be summed up, each with what is missing. With a process
type, only the processes of that type or of a type below it.
-}
summaries :: State -> UUID -> UUID -> Maybe UUID -> Either Problem ([(UUID, Problem)], [(UUID, Summary)])
summaries s agent currency type_ = do
    known s (TType TType.Agent) agent
    known s (HType HType.ResourceType) currency
    traverse_ (known s (HType HType.ProcessType)) type_
    pure (filter (tookPart . snd) <$> partitionEithers [bimap (p,) (p,) (sumUp (Map.findWithDefault [] p taken)) | p <- Map.keys s.processes, all (isAscendantOf s p) type_])
  where
    sumUp = summing s agent currency
    taken = Map.fromListWith (flip (<>)) [(r.process, [r]) | r <- Map.elems s.reconciliations]
    tookPart x = not (null x.received && null x.givenBack && null x.provided && null x.takenBack)

{- | How much of each thing moved and stayed moved: what went one way, less
what came back. A thing that came back in full, or that only came back, did
not stay.
-}
kept :: [Piece] -> [Piece] -> Map.Map Stocked Rational
kept went back = Map.filter (> 0) (Map.fromListWith (+) ([(p.stocked, p.quantity) | p <- went] <> [(p.stocked, negate p.quantity) | p <- back]))

-- | What was sold, from what stayed in and what stayed out.
trade :: Map.Map Stocked Rational -> Map.Map Stocked Rational -> Rational -> Rational -> Sold
trade stayed out cost revenue = case Map.toList out of
    [] -> NothingProvided
    [(stocked, quantity)] -> case ([other | other <- Map.keys stayed, isLot other, other /= stocked], Map.findWithDefault 0 stocked stayed) of
        (other : others, _) -> OtherLotsReceived (other : others)
        ([], 0) -> NeverReceived stocked
        ([], bought) ->
            let unitCost = cost / bought
                costOfSold = quantity * unitCost
             in Sold Margin{stocked, bought, unitCost, quantity, costOfSold, margin = revenue - costOfSold}
    several -> SeveralProvided (map fst several)
  where
    isLot = \case
        Lot _ _ -> True
        Kind _ -> False

-- | What a shared cost is split by: what the lots of each process count for.
data Key = Key
    { by :: By
    , unit :: UUID
    -- ^ The resource type the lots are counted in: kilos, pallets.
    , roundedUp :: Bool
    -- ^ Count each lot in whole units: a started pallet is a pallet.
    , at :: At
    , among :: Maybe UUID
    -- ^ Only the lots that are this one, of this resource type, or in this group on the day counted: the lots of one container.
    }
    deriving (Eq, Show)

-- | What each lot counts for.
data By
    = -- | what that agent has of it in its hands
      HeldBy UUID
    | {- | the figure of that name the lot carries on the day, counted in the
      resource type of the lot: what a warehouse keeper wrote on its statement
      of the week, which is not what the events say it holds. A lot with no
      such figure on the day counts for nothing.
      -}
      Figure Text
    deriving (Eq, Show)

data At
    = OnDay Day
    | -- | the highest count of each lot between two days, both included
      PeakBetween Day Day
    deriving (Eq, Show)

{- | The reconciliations that split an event between the processes, each
for the share of the key its lots weigh. The lots of a process are the
resources of the events already reconciled with it. A lot taken by several
processes cannot weigh: what is held of it is counted for the lot, not for
each process.
-}
split :: State -> Key -> UUID -> Either Problem [Reconciliation]
split s key eventId = do
    e <- lookupEvent s eventId
    whole <- moved s e
    lotsOf <- Map.fromListWith (\new old -> nubOrd (old <> new)) . concat <$> traverse lots (Map.elems s.reconciliations)
    traverse_ (\u -> unless (Map.member u s.index) (Left (AmongNothing u))) key.among
    -- a figure is not what the events say: a split by a figure reads no stock, and no event can refuse it
    stocks <- case key.by of
        HeldBy _ -> traverse stockOn days
        Figure _ -> pure [(day, Map.empty) | day <- days]
    -- a lot the key leaves out is not asked which process holds it
    let takenBy = Map.fromListWith (<>) [(lot, [process]) | (process, held) <- Map.toList lotsOf, lot <- held]
        -- a resource entered again under another type is still the lot a process took
        taken = Set.fromList [resource | Lot resource _ <- Map.keys takenBy]
    mapM_ (Left . SharedLot) [resource | (lot@(Lot resource _), _ : _ : _) <- Map.toList takenBy, any (\(day, _) -> counts day lot) stocks]
    -- a lot that counts, that the key keeps and that no process took would be left out without a word
    traverse_ (stray taken) stocks
    weights <- traverse (traverse (fmap sum . traverse (weight stocks))) (Map.toList lotsOf)
    let total = sum (map snd weights)
    unless (total /= 0) . Left $ case (key.by, key.among) of
        (HeldBy holder, Nothing) -> NothingHeld holder lastDay
        (HeldBy holder, Just u) -> NothingAmong holder u lastDay
        (Figure name, among) -> NothingCounted name among lastDay
    pure [Reconciliation{qty = whole * w / total, event = eventId, process} | (process, w) <- weights, w > 0]
  where
    (days, lastDay) = case key.at of
        OnDay day -> ([day], day)
        PeakBetween from to -> ([from .. to], to)
    lots r = do
        e <- lookupEvent s r.event
        pure [(r.process, [normal lot]) | lot <- onlyLot (stockedBy e.flow)]
    onlyLot = \case
        lot@(Lot _ _) -> [lot]
        Kind _ -> []
    -- a figure is carried by the resource, whatever type an event knew it under: it is counted once, under the type it has now
    normal = \case
        Lot resource entered -> case key.by of
            HeldBy _ -> Lot resource entered
            Figure _ -> Lot resource (maybe entered (.type_) (Map.lookup resource s.resources))
        Kind kind -> Kind kind
    stockOn day = case balances (asOf day s) of
        ([], stock) -> Right (day, stock)
        (problem : _, _) -> Left problem
    counts day lot = all (stockedWithin day s lot) key.among
    -- the highest count of a lot over the days of the key
    weight stocks lot = foldr max 0 <$> traverse (count lot) stocks
    -- a lot that counts for nothing weighs nothing, whatever it is counted in: only what counts needs a unit
    count lot (day, stock)
        | not (counts day lot) = pure 0
        | otherwise = had day stock lot >>= \held -> if held <= 0 then pure 0 else turned s day (Counted key.unit key.roundedUp) lot held
    had day stock lot = case (key.by, lot) of
        (HeldBy holder, _) -> pure (maybe 0 (.control) (Map.lookup (holder, lot) stock))
        (Figure name, Lot resource _) -> figure name day resource
        (Figure _, Kind _) -> pure 0
    figure name day resource =
        maybe (pure 0) (first (NoFigure name resource) . eval s day resource . (.expr)) (heldOn day s (FieldKey (TType TType.Resource) resource name))
    stray taken (day, stock) = case key.by of
        HeldBy holder -> mapM_ Left [HeldInNoProcess holder resource day | ((h, lot@(Lot resource _)), balance) <- Map.toList stock, h == holder, balance.control > 0, counts day lot, resource `Set.notMember` taken]
        Figure name -> for_ [r | r <- Map.elems s.resources, r.uuid `Set.notMember` taken, counts day (Lot r.uuid r.type_)] $ \r -> do
            counted <- figure name day r.uuid
            unless (counted <= 0) (Left (CountedInNoProcess name r.uuid day))
