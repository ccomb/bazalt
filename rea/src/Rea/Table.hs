{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE TupleSections #-}

{- | A table shown to a client (ADR 0034), computed: the rows of its view
that it keeps, read for an agent, each as the cells of its columns, gathered
and totalled. A table computes nothing of the business: every cell is one
a view gives, and a total only adds up a column.
-}
module Rea.Table (
    Cell (..),
    Gathered (..),
    Line (..),
    Opened (..),
    Sheet (..),
    sheet,
    readWithContract,
    showsProposed,
    tableAt,
    tables,
) where

import Commitment.Commitment qualified as Commitment (Commitment (..))
import Configuration (Configuration (..))
import Configuration.Table (Asked (..), Counted (..), FollowUpRows (..), FollowUpShown (..), MovementRows (..), MovementShown (..), PositionRows (..), PositionShown (..), ProcessColumn (..), ProcessRows (..), ProcessShown (..), Rows (..), ScheduleColumn (..), ScheduleRows (..), ScheduleShown (..), Side (..), Since (..), StatementRows (..), StatementShown (..), StockRows (..), StockShown (..), Table (..))
import Configuration.Table.FollowUpColumn qualified as Follow
import Configuration.Table.MovementColumn qualified as Passed
import Configuration.Table.PositionColumn qualified as Stood
import Configuration.Table.StatementColumn qualified as Stated
import Configuration.Table.StockColumn qualified as Stock
import Contract.Contract qualified as Contract (Contract (..))
import Control.Monad (mfilter, unless)
import Data.Bifunctor (bimap)
import Data.Containers.ListUtils (nubOrd)
import Data.Either (partitionEithers)
import Data.Foldable (toList, traverse_)
import Data.List (sortOn)
import Data.Map.Strict qualified as Map
import Data.Maybe (isJust)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Time.Calendar (Day, fromGregorian, toGregorian)
import Data.Time.Calendar.Month (Month)
import Data.Traversable (for)
import Data.UUID (UUID)
import Hierarchy.Type qualified as HType
import Rea.Balance (Balance (..), Moved (..), Stocked (..), balances, inStock, movedBetween, stockedBy, stockedWithin, unitOf)
import Rea.Balance qualified as Balance (countedIn)
import Rea.Calendar (dayOf)
import Rea.Due qualified as Due (Way (..))
import Rea.Exchange (FollowUp (..), known, leftToCall, leftToFulfil)
import Rea.Exchange qualified as Exchange (followUps)
import Rea.Hierarchy qualified as Hierarchy (within)
import Rea.Position (Position (..), positions)
import Rea.Position qualified as Position (balance)
import Rea.Problem (Problem (KeptByNothing, OpensNothing, ReadWithNothing, ReadWithTooMuch), describe)
import Rea.Process (Summary (..), summaries)
import Rea.Process qualified as Process (Margin (..), Sold (..), whyNoMargin)
import Rea.Schedule (Row (..), Schedule (..), contractOfRow)
import Rea.Schedule qualified as Schedule (schedule)
import Rea.State (ConfigKey (TableKey), State (..))
import Rea.Statement qualified as Statement (Account (..), open, remaining, statement)
import Rea.Status qualified as Status
import Status (Born (..), Status (..))
import Type (Type (..))
import Typed.Type qualified as TType

-- | What a table shows at the crossing of a row and a column.
data Cell
    = Blank
    | OnDay Day
    | InMonth Month
    | -- | an item of the journal, with its kind
      Names Type UUID
    | -- | a quantity of a resource type, that adds up with others of the same
      Counts Rational UUID
    | -- | a quantity of a resource type for one of something: it does not add up
      Rate Rational UUID
    | -- | the status a row was given (ADR 0035)
      Stands Status
    deriving (Eq, Ord, Show)

{- | The rows that share what the table gathers by, and for each column its
totals: one per resource type it counts, none for a column that counts
nothing or in a table that totals nothing.
-}
data Gathered = Gathered
    { by :: Maybe Cell
    , rows :: [Line]
    , totals :: [[(UUID, Rational)]]
    }
    deriving (Eq, Show)

-- | A row: its cells, the table it opens when it opens one, and whether the totals count it.
data Line = Line
    { cells :: [Cell]
    , opens :: Maybe Opened
    , counted :: Bool
    }
    deriving (Eq, Show)

-- | A table to read with a value: what a row opens.
data Opened = Opened
    { table :: UUID
    , with :: UUID
    }
    deriving (Eq, Show)

data Sheet = Sheet
    { name :: Text
    , headings :: [Text]
    , gathered :: [Gathered]
    , problems :: [Problem]
    -- ^ What the view could not compute.
    , unread :: [(Type, UUID, Text)]
    -- ^ The items that have no row, or a row with cells left empty, each with why.
    }
    deriving (Eq, Show)

-- | The tables of the journal, by name.
tables :: State -> [Table]
tables s = sortOn (.name) [t | TableDisplay t <- Map.elems s.configs]

-- | The table of that identifier, when the journal holds one.
tableAt :: State -> UUID -> Maybe Table
tableAt s u = case Map.lookup (TableKey u) s.configs of
    Just (TableDisplay t) -> Just t
    Just ZoneDisplay{} -> Nothing
    Just MenuDisplay{} -> Nothing
    Nothing -> Nothing

-- | Whether a table follows the contract its reader gives.
readWithContract :: Table -> Bool
readWithContract table = case table.rows of
    FromSchedule _ -> False
    FromProcesses _ -> False
    FromStatement _ -> False
    FromStock _ -> False
    FromPosition _ -> False
    FromMovements _ -> False
    FromFollowUps asked -> case asked.contract of
        AtReading -> True
        Every -> False
        Fixed _ -> False

-- | Whether a table also shows what waits for a yes.
showsProposed :: Table -> Bool
showsProposed table = case table.rows of
    FromSchedule _ -> False
    FromProcesses _ -> False
    FromStatement _ -> False
    FromStock _ -> False
    FromPosition _ -> False
    FromMovements _ -> False
    FromFollowUps asked -> asked.proposedToo

{- | A table read for an agent on a day, with the value its reader gives when
it takes one: the day says which groups an item is in. Nothing is totalled in
a table that keeps both what the agent provides and what it receives: the two
do not add up. The state is the whole journal: a table reads what counts
(ADR 0035), and a row that waits for a yes only when it says it shows them.
-}
sheet :: State -> Day -> UUID -> Maybe UUID -> Table -> Either Problem Sheet
sheet whole day agent given table = do
    known s (TType TType.Agent) agent
    case table.rows of
        FromFollowUps asked -> do
            contract <- case (asked.contract, given) of
                (Every, Nothing) -> Right Nothing
                (Fixed u, Nothing) -> Right (Just u)
                (AtReading, Just u) -> Right (Just u)
                (AtReading, Nothing) -> Left ReadWithNothing
                (Every, Just _) -> Left ReadWithTooMuch
                (Fixed _, Just _) -> Left ReadWithTooMuch
            let waits = Status.waits whole
            -- nothing counts yet in a contract that waits: its rows are all among those that wait
            (failed, counting) <- if asked.proposedToo && any waits contract then Right ([], []) else Exchange.followUps s (Just agent) contract
            -- a commitment that waits is followed as if it counted, alone: with its contract and what it is exchanged for, without what else waits
            -- of the contract asked for only: a commitment of another contract is followed on a state that may not hold this one
            proposed <- for [c.uuid | asked.proposedToo, c <- Map.elems whole.commitments, all ((== c.contract) . Just) contract, waits c.uuid] $ \u ->
                bimap (filter ((== u) . (.uuid) . fst)) (filter (\(c, _, _) -> c.uuid == u)) <$> Exchange.followUps (Status.countedBut (Set.singleton u) whole) (Just agent) contract
            let followed = map (,True) counting <> map (,False) (concatMap snd proposed)
                unfollowed = failed <> concatMap fst proposed
            let (opened, unopened) = opening asked.opens
            let provides c = c.provider == agent
                -- a volume is followed for an agent that is party to one of its calls only: it has no way for that agent
                party c = agent `elem` [c.provider, c.receiver]
                kept ((c, _, _), _) = all (\case Provides -> provides c; Receives -> c.receiver == agent) asked.side
                aside = [c | isJust asked.side, ((c, _, _), _) <- followed, not (party c)]
                unit c = unitOf (stockedBy c.flow)
                cell ((c, clauseOf, follow), counts) = \case
                    Follow.Status -> if counts then maybe Blank Stands (Map.lookup c.uuid whole.statuses) else Stands (Born Proposed)
                    Follow.Due -> OnDay (dayOf c.when)
                    Follow.Contract -> maybe Blank (Names (TType TType.Contract) . (.uuid)) clauseOf
                    Follow.Provider -> Names (TType TType.Agent) c.provider
                    Follow.Receiver -> Names (TType TType.Agent) c.receiver
                    Follow.Partner
                        | provides c -> Names (TType TType.Agent) c.receiver
                        | party c -> Names (TType TType.Agent) c.provider
                        | otherwise -> Blank
                    Follow.Resource -> case stockedBy c.flow of
                        Lot lot _ -> Names (TType TType.Resource) lot
                        Kind _ -> Blank
                    Follow.ResourceType -> Names (HType HType.ResourceType) (unit c)
                    Follow.Promised -> Counts follow.promise (unit c)
                    Follow.Called -> Counts follow.called (unit c)
                    Follow.Fulfilled -> Counts follow.fulfilled (unit c)
                    Follow.LeftToCall -> Counts (leftToCall follow) (unit c)
                    Follow.LeftToFulfil -> Counts (leftToFulfil follow) (unit c)
            pure
                Sheet
                    { name = table.name
                    , headings = map (.heading) asked.shown
                    , gathered =
                        gather
                            (isJust asked.side)
                            (\row -> cell row <$> asked.gatheredBy)
                            (\row@((_, clauseOf, _), counts) -> Line (map (cell row . (.column)) asked.shown) (mfilter readable (Opened <$> opened <*> fmap (.uuid) clauseOf)) counts)
                            (filter kept followed)
                    , problems = unopened
                    , unread =
                        [(TType TType.Commitment, c.uuid, describe problem) | (c, problem) <- unfollowed]
                            <> [(TType TType.Commitment, c.uuid, "The agent is party to a call made within this commitment and not to the commitment itself: a table that keeps one way leaves it out.") | c <- aside]
                    }
        FromStatement asked -> do
            unasked
            traverse_ held asked.partnerWithin
            traverse_ held asked.resourceTypeWithin
            let (problems, accounts) = Statement.statement s agent
                provides account = case account.way of
                    Due.Provides -> True
                    Due.Receives -> False
                kept account =
                    all (\case Provides -> provides account; Receives -> not (provides account)) asked.side
                        && all (within account.partner) asked.partnerWithin
                        && all (within account.resourceType) asked.resourceTypeWithin
                        && (not asked.openOnly || Statement.open account)
                cell account = \case
                    Stated.Provider -> Names (TType TType.Agent) (if provides account then agent else account.partner)
                    Stated.Receiver -> Names (TType TType.Agent) (if provides account then account.partner else agent)
                    Stated.Partner -> Names (TType TType.Agent) account.partner
                    Stated.ResourceType -> Names (HType HType.ResourceType) account.resourceType
                    Stated.Promised -> Counts account.promised account.resourceType
                    Stated.Settled -> Counts account.settled account.resourceType
                    Stated.Remaining -> Counts (Statement.remaining account) account.resourceType
                    Stated.Unpromised -> Counts account.unpromised account.resourceType
            pure
                Sheet
                    { name = table.name
                    , headings = map (.heading) asked.shown
                    , gathered = gather (isJust asked.side) (\account -> cell account <$> asked.gatheredBy) (\account -> Line (map (cell account . (.column)) asked.shown) Nothing True) (filter kept accounts)
                    , problems
                    , unread = []
                    }
        FromStock asked -> do
            unasked
            traverse_ held asked.resourceTypeWithin
            traverse_ (known s (HType HType.ResourceType) . (.unit)) asked.countedIn
            let (uncounted, counted) = balances s
                -- a row is filtered and named by its own resource type; only its figures are converted
                converted (what, balance) = case asked.countedIn of
                    Nothing -> Right (what, unitOf what, balance)
                    Just to -> bimap (what,) (what,to.unit,) (Balance.countedIn s day to what balance)
                (unconverted, rows) = partitionEithers [converted (what, balance) | ((who, what), balance) <- Map.toList counted, who == agent, inStock balance, all (stockedWithin day s what) asked.resourceTypeWithin]
                cell (what, unit, balance) = \case
                    Stock.Resource -> case what of
                        Lot lot _ -> Names (TType TType.Resource) lot
                        Kind _ -> Blank
                    Stock.ResourceType -> Names (HType HType.ResourceType) (unitOf what)
                    Stock.Owns -> Counts balance.rights unit
                    Stock.Holds -> Counts balance.control unit
            pure
                Sheet
                    { name = table.name
                    , headings = map (.heading) asked.shown
                    , gathered =
                        gather
                            True
                            (\row -> cell row <$> asked.gatheredBy)
                            (\row -> Line (map (cell row . (.column)) asked.shown) Nothing True)
                            rows
                    , problems = uncounted
                    , unread =
                        [ (kind, item, describe problem)
                        | (what, problem) <- unconverted
                        , let (kind, item) = case what of
                                Lot lot _ -> (TType TType.Resource, lot)
                                Kind resourceType -> (HType HType.ResourceType, resourceType)
                        ]
                    }
        FromPosition asked -> do
            unasked
            let (problems, standing) = positions s agent asked.towards
                cell ((month, unit), position) = \case
                    Stood.Month -> InMonth month
                    Stood.ResourceType -> Names (HType HType.ResourceType) unit
                    Stood.Owes -> Counts position.owes unit
                    Stood.IsOwed -> Counts position.isOwed unit
                    Stood.Balance -> Counts (Position.balance position) unit
            pure
                Sheet
                    { name = table.name
                    , headings = map (.heading) asked.shown
                    , gathered =
                        gather
                            True
                            (\row -> cell row <$> asked.gatheredBy)
                            (\row -> Line (map (cell row . (.column)) asked.shown) Nothing True)
                            (Map.toList standing)
                    , problems
                    , unread = []
                    }
        FromMovements asked -> do
            unasked
            traverse_ held asked.resourceTypeWithin
            let (year, month, _) = toGregorian day
                from = case asked.since of
                    StartOfMonth -> fromGregorian year month 1
                    StartOfYear -> fromGregorian year 1 1
                (problems, moved) = movedBetween s from day
                cell (unit, passed) = \case
                    Passed.ResourceType -> Names (HType HType.ResourceType) unit
                    Passed.Received -> Counts passed.received unit
                    Passed.Provided -> Counts passed.provided unit
            pure
                Sheet
                    { name = table.name
                    , headings = map (.heading) asked.shown
                    , -- one row per resource type: a total would say each row again
                      gathered =
                        gather
                            False
                            (const Nothing)
                            (\row -> Line (map (cell row . (.column)) asked.shown) Nothing True)
                            [(unit, passed) | ((who, unit), passed) <- Map.toList moved, who == agent, all (within unit) asked.resourceTypeWithin]
                    , problems
                    , unread = []
                    }
        FromSchedule asked -> do
            unasked
            traverse_ held asked.partnerWithin
            traverse_ held asked.resourceTypeWithin
            let book = Schedule.schedule s
                (opened, unopened) = opening asked.opens
                provides row = row.provider == agent
                partner row = if provides row then row.receiver else row.provider
                kept row =
                    agent `elem` [row.provider, row.receiver]
                        && all (\case Provides -> provides row; Receives -> row.receiver == agent) asked.side
                        && all (within (partner row)) asked.partnerWithin
                        && all (within row.resourceType) asked.resourceTypeWithin
                cell row = \case
                    Due -> OnDay row.due
                    Provider -> Names (TType TType.Agent) row.provider
                    Receiver -> Names (TType TType.Agent) row.receiver
                    Partner -> Names (TType TType.Agent) (partner row)
                    ResourceType -> Names (HType HType.ResourceType) row.resourceType
                    Amount -> Counts row.amount row.resourceType
                    Settled -> Counts row.settled row.resourceType
                    Remaining -> Counts (row.amount - row.settled) row.resourceType
                    Contract -> maybe Blank (Names (TType TType.Contract)) (contractOfRow s row)
            pure
                Sheet
                    { name = table.name
                    , headings = map (.heading) asked.shown
                    , gathered =
                        gather
                            (isJust asked.side)
                            (\row -> cell row <$> asked.gatheredBy)
                            (\row -> Line (map (cell row . (.column)) asked.shown) (Opened <$> opened <*> contractOfRow s row) True)
                            (filter kept book.rows)
                    , problems = book.problems <> unopened
                    , unread = []
                    }
        FromProcesses asked -> do
            unasked
            (failed, summed) <- summaries s agent asked.valuedIn asked.under
            let stock = \case
                    Lot lot _ -> Names (TType TType.Resource) lot
                    Kind kind -> Names (HType HType.ResourceType) kind
                sold f = \case
                    Process.Sold m -> f m
                    Process.NothingProvided -> Blank
                    Process.SeveralProvided _ -> Blank
                    Process.OtherLotsReceived _ -> Blank
                    Process.NeverReceived _ -> Blank
                cell (process, x) = \case
                    Process -> Names (TType TType.Process) process
                    Cost -> Counts x.cost asked.valuedIn
                    Revenue -> Counts x.revenue asked.valuedIn
                    SoldItem -> sold (stock . (.stocked)) x.sold
                    Bought -> sold (\m -> Counts m.bought (unitOf m.stocked)) x.sold
                    UnitCost -> sold (\m -> Rate m.unitCost asked.valuedIn) x.sold
                    SoldQuantity -> sold (\m -> Counts m.quantity (unitOf m.stocked)) x.sold
                    CostOfSold -> sold (\m -> Counts m.costOfSold asked.valuedIn) x.sold
                    Margin -> sold (\m -> Counts m.margin asked.valuedIn) x.sold
            pure
                Sheet
                    { name = table.name
                    , headings = map (.heading) asked.shown
                    , gathered = gather True (\row -> cell row <$> asked.gatheredBy) (\row -> Line (map (cell row . (.column)) asked.shown) Nothing True) summed
                    , problems = []
                    , unread =
                        [(TType TType.Process, process, describe problem) | (process, problem) <- failed]
                            <> [(TType TType.Process, process, why) | any (margined . (.column)) asked.shown, (process, x) <- summed, unsold x.sold, why <- toList (Process.whyNoMargin x.sold)]
                    }
  where
    -- a table that takes no value from its reader is given none
    unasked = maybe (Right ()) (const (Left ReadWithTooMuch)) given
    -- the table the rows open, when it can be read with their contract; else why no row opens it
    opening = \case
        Nothing -> (Nothing, [])
        Just target
            | any readWithContract (tableAt s target) -> (Just target, [])
            | otherwise -> (Nothing, [OpensNothing target])
    -- a contract that does not count is in no table but one that shows what waits
    readable o = Map.member o.with s.contracts || any showsProposed (tableAt s o.table)
    s = Status.counted whole
    held u = unless (Map.member u s.index) (Left (KeptByNothing u))
    -- the item itself, a type above it, or a group it is in on that day, or a group above that one
    within = Hierarchy.within day s
    -- a process that sold nothing yet has no margin to show: only one whose margin cannot be worked out is named
    unsold = \case
        Process.NothingProvided -> False
        Process.Sold _ -> False
        Process.SeveralProvided _ -> True
        Process.OtherLotsReceived _ -> True
        Process.NeverReceived _ -> True
    margined = \case
        Process -> False
        Cost -> False
        Revenue -> False
        SoldItem -> True
        Bought -> True
        UnitCost -> True
        SoldQuantity -> True
        CostOfSold -> True
        Margin -> True

{- | Rows gathered by what one of their cells shows, each group with its
totals. The groups come in the order of their first row, and the rows of a
group in the order the view gives them.
-}
gather :: Bool -> (row -> Maybe Cell) -> (row -> Line) -> [row] -> [Gathered]
gather adds by line rows =
    [ Gathered{by = shared, rows = shown, totals = totalled shown}
    | shared <- nubOrd (map by rows)
    , let shown = [line row | row <- rows, by row == shared]
    ]
  where
    -- a row that waits keeps its place in every column and adds nothing: a group of such rows has a total per column, each empty
    totalled shown = map (Map.toList . Map.fromListWith (+) . concat) (columns [map (added row.counted) row.cells | row <- shown])
    added counted cell = if adds && counted then counts cell else []
    counts = \case
        Counts quantity unit -> [(unit, quantity)]
        Rate _ _ -> []
        Stands _ -> []
        Names _ _ -> []
        OnDay _ -> []
        InMonth _ -> []
        Blank -> []
    columns = foldr (zipWith (:)) (repeat [])
