{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The tables shown to a client (ADR 0034): a view under the client's own
headings, kept in the journal as configuration, and read for an agent.
-}
module Gateway.Catalogue.Table (
    tabling,
) where

import Configuration (Configuration (..))
import Configuration.Table qualified as Table
import Configuration.Table.FollowUpColumn qualified as FollowUp
import Control.Monad (unless, void, when)
import Data.Aeson (FromJSON, ToJSON)
import Data.Bifunctor (first)
import Data.Foldable (traverse_)
import Data.Maybe (catMaybes, fromMaybe)
import Data.Scientific (Scientific)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Calendar (Day)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import GHC.Generics (Generic)
import Gateway.Catalogue.Common (Ref (..), agentKind, contractKind, found, present, ref, resourceTypeKind, seenOn, shown, today, unprocessable)
import Gateway.Catalogue.FollowUpColumn (FollowUpColumn, followUpColumn)
import Gateway.Catalogue.MovementColumn (MovementColumn, movementColumn)
import Gateway.Catalogue.PositionColumn (PositionColumn, positionColumn)
import Gateway.Catalogue.StatementColumn (StatementColumn, statementColumn)
import Gateway.Catalogue.Status (StatusShown, statusShown)
import Gateway.Catalogue.StockColumn (StockColumn, stockColumn)
import Gateway.Operation (About (..), Closed (..), Operation, Refusal (..), ToSchema, command, derivedUuid, query)
import Hierarchy.Type qualified as HType
import Payload (Payload (Configured, Unconfigured))
import Rea.Problem (describe)
import Rea.State (Entry (..), State (..))
import Rea.Status qualified as Status (counted)
import Rea.Table (Cell (..), Gathered (..), Line (..), Opened (..), Sheet (..), readWithContract, sheet, showsProposed, tableAt)
import Rea.Table qualified as Sheet (tables)
import Type (Type (..))
import Typed.Type qualified as TType

tabling :: [Operation State]
tabling = [addTable, removeTable, listTables, readTable]

-- ---------------------------------------------------------------------------
-- Saying a table
-- ---------------------------------------------------------------------------

data Way = Provides | Receives
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Way

data ScheduleColumn = Due | Provider | Receiver | Partner | ResourceType | Amount | Settled | Remaining | Contract
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed ScheduleColumn

data ScheduleHeaded = ScheduleHeaded {column :: ScheduleColumn, heading :: Text}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed ScheduleHeaded

data ScheduleAsked = ScheduleAsked
    { way :: Maybe Way
    , partnerWithin :: Maybe UUID
    , resourceTypeWithin :: Maybe UUID
    , columns :: [ScheduleHeaded]
    , gatheredBy :: Maybe ScheduleColumn
    , opens :: Maybe UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed ScheduleAsked

data ProcessColumn = Process | Cost | Revenue | SoldItem | Bought | UnitCost | SoldQuantity | CostOfSold | Margin
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed ProcessColumn

data ProcessHeaded = ProcessHeaded {column :: ProcessColumn, heading :: Text}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed ProcessHeaded

data ProcessesAsked = ProcessesAsked
    { valuedIn :: UUID
    , type_ :: Maybe UUID
    , columns :: [ProcessHeaded]
    , gatheredBy :: Maybe ProcessColumn
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed ProcessesAsked

data FollowUpHeaded = FollowUpHeaded {column :: FollowUpColumn, heading :: Text}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed FollowUpHeaded

data FollowUpsAsked = FollowUpsAsked
    { contract :: Maybe UUID
    , contractAtReading :: Maybe Bool
    , way :: Maybe Way
    , columns :: [FollowUpHeaded]
    , gatheredBy :: Maybe FollowUpColumn
    , opens :: Maybe UUID
    , proposedToo :: Maybe Bool
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed FollowUpsAsked

data StatementHeaded = StatementHeaded {column :: StatementColumn, heading :: Text}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed StatementHeaded

data StatementAsked = StatementAsked
    { way :: Maybe Way
    , partnerWithin :: Maybe UUID
    , resourceTypeWithin :: Maybe UUID
    , openOnly :: Maybe Bool
    , columns :: [StatementHeaded]
    , gatheredBy :: Maybe StatementColumn
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed StatementAsked

data StockHeaded = StockHeaded {column :: StockColumn, heading :: Text}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed StockHeaded

data StockAsked = StockAsked
    { resourceTypeWithin :: Maybe UUID
    , countedIn :: Maybe UUID
    , roundUp :: Maybe Bool
    , columns :: [StockHeaded]
    , gatheredBy :: Maybe StockColumn
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed StockAsked

data PositionHeaded = PositionHeaded {column :: PositionColumn, heading :: Text}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed PositionHeaded

data PositionAsked = PositionAsked
    { towards :: UUID
    , columns :: [PositionHeaded]
    , gatheredBy :: Maybe PositionColumn
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed PositionAsked

data MovementHeaded = MovementHeaded {column :: MovementColumn, heading :: Text}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed MovementHeaded

data Since = StartOfMonth | StartOfYear
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Since

data MovementsAsked = MovementsAsked
    { since :: Since
    , resourceTypeWithin :: Maybe UUID
    , columns :: [MovementHeaded]
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed MovementsAsked

data AddTable = AddTable
    { name :: Text
    , schedule :: Maybe ScheduleAsked
    , processes :: Maybe ProcessesAsked
    , followUps :: Maybe FollowUpsAsked
    , statement :: Maybe StatementAsked
    , stock :: Maybe StockAsked
    , position :: Maybe PositionAsked
    , movements :: Maybe MovementsAsked
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AddTable

scheduleColumn :: ScheduleColumn -> Table.ScheduleColumn
scheduleColumn = \case
    Due -> Table.Due
    Provider -> Table.Provider
    Receiver -> Table.Receiver
    Partner -> Table.Partner
    ResourceType -> Table.ResourceType
    Amount -> Table.Amount
    Settled -> Table.Settled
    Remaining -> Table.Remaining
    Contract -> Table.Contract

processColumn :: ProcessColumn -> Table.ProcessColumn
processColumn = \case
    Process -> Table.Process
    Cost -> Table.Cost
    Revenue -> Table.Revenue
    SoldItem -> Table.SoldItem
    Bought -> Table.Bought
    UnitCost -> Table.UnitCost
    SoldQuantity -> Table.SoldQuantity
    CostOfSold -> Table.CostOfSold
    Margin -> Table.Margin

{- | Say so when what rows are kept by is not in the journal, or is of a kind
no row could be kept by: the table would be written and every reading of it
would be empty.
-}
keptBy :: State -> Text -> [Type] -> UUID -> Either Refusal ()
keptBy s field kinds u = do
    entry <- found "item, type or group" s.index u
    unless (entry.kind `elem` kinds) $
        Left (InvalidInput ("\"" <> field <> "\" is given something of another kind than it can keep rows by: " <> T.pack (show entry.kind) <> "."))

addTable :: Operation State
addTable =
    command
        About
            { name = "add_table"
            , title = "Add a table shown to a client"
            , description =
                "Add a table: a view of the engine under the client's own words, read later with read_table for any agent. Give its \"name\" and exactly one of \
                \\"schedule\", \"processes\", \"follow_ups\", \"statement\", \"stock\", \"position\" or \"movements\". Each takes \"columns\", in the order shown, each a \"column\" of that view under its \"heading\" in the client's words, \
                \and, but for \"movements\", \"gathered_by\", the column whose value gathers the rows (the supplier, or the due date, day by day), with a total per group. \
                \\"schedule\" is what falls due between the agent the table is read for and the others: \"way\" keeps what it \"provides\" (what it has to pay or deliver) \
                \or what it \"receives\"; \"partner_within\" keeps the rows whose other party is of that agent type or in that group (the suppliers); \
                \\"resource_type_within\" keeps the rows of that resource type, of a type below it or in that group (the currencies, so that goods to deliver are left out). \
                \Its column \"partner\" is the other party, \"remaining\" is the amount less what is settled. Without \"way\" nothing is totalled: \
                \what is owed and what is due do not add up. \
                \\"processes\" is one row per process (a deal, a project) the agent took part in, as process_summaries gives them, valued in the resource type \"valued_in\" \
                \(a currency); \"type\" keeps the processes of one process type. Its columns after \"revenue\" are empty for a process that has no margin. \
                \\"follow_ups\" is one row per commitment entered on its own that the agent provides or receives, as follow_ups gives them: what is promised, called and fulfilled, and what is left. \
                \\"contract\" keeps the clauses of that one contract; \"contract_at_reading\": true makes a table that follows the contract given when it is read, \
                \with \"with\" in read_table; with neither, every commitment of the agent is followed. \"proposed_too\": true also shows the commitments that wait for a yes, as if they counted and out of every total, and then needs the column \"status\", empty on a row no status was given to. \"way\" keeps what the agent provides or receives, \
                \and without it nothing is totalled. A volume the agent is party to by one of its calls only is listed without \"way\", with no \"partner\", \
                \and named among the problems with one. \
                \\"opens\", in \"schedule\" and in \"follow_ups\", is the table a row opens: one made with \"contract_at_reading\", read with the contract of the row \
                \(a line of what is due opens where its contract stands). A row in no contract opens nothing, \
                \nor does one whose contract waits for a yes, unless the table to open is made with \"proposed_too\". \
                \\"statement\" is one row per other agent (\"partner\"), resource type and way, as statement gives them: what is \"promised\" between the two, \
                \\"settled\", \"remaining\", and \"unpromised\", which is what was handed over beyond any promise (a payment in excess). \
                \It keeps rows by \"way\", \"partner_within\" and \"resource_type_within\" as \"schedule\" does, and with \"open_only\": true \
                \only those with something remaining or unpromised. Its rows open no table: a line gathers several contracts. \
                \\"stock\" is one row per thing the agent the table is read for owns or holds, as stock gives them: the \"resource\" when it is followed on its own (a lot), \
                \its \"resource_type\", what the agent \"owns\" and what it \"holds\". \"resource_type_within\" keeps the rows counted in that resource type, in one below it \
                \or in one of that group, and the lots put in that group themselves: the goods for a table of the stock, the lots of one cold room, the currencies for a table of the money the agent has. \
                \A figure is what came in minus what went out since the first fact of the journal: money shows below zero when the journal holds none the agent had before its first payment. \
                \Each row is counted in its own resource type, and a total adds up the lots of one resource type. With \"counted_in\", what is owned and held is converted \
                \into that resource type through the equivalences of the day the table is read (kilos into pallets), and every row adds up in one total; \"round_up\": true then counts \
                \a started unit as a whole one, below zero as above, row by row, so a total is the sum of the rounded rows. The \"resource_type\" of a row stays its own, and \"resource_type_within\" \
                \reads it before any conversion. A row that cannot be converted is left out, never shown as zero, and named among the problems with why. Its rows open no table. \
                \\"position\" is where the agent the table is read for stands \"towards\" another agent (a State for its taxes), for the commitments that terms created between the two, \
                \as position gives it: one row per \"month\" in which they arose and per \"resource_type\", with what the agent \"owes\", what it \"is_owed\" and the \"balance\" \
                \(is owed minus owes: below zero when the agent has to pay). Towards a State this is the tax due, the tax recoverable and the position of each month. \
                \A total adds up the months of a group: gathered by \"month\", each month has its own total and nothing adds them up. Its rows open no table. \
                \\"movements\" is what the agent the table is read for \"received\" and what it \"provided\", each added up on its own as movements gives them, one row per \"resource_type\": \
                \the money received this month, the money paid this year. \"since\" says the first day counted, from the day the table is read: \"start_of_month\" is the first day of its month \
                \and \"start_of_year\" the first of January of its year; the last day counted is the day the table is read, so a past month is read as of its last day. \
                \\"resource_type_within\" keeps the rows counted in that resource type, in one below it or in one of that group. It has no total, each row being one already, and its rows open no table. \
                \The identifier of the table is the \"uuid\" under \"table\" in the fact written. A table computes nothing: a figure no column gives is not a table's to give."
            }
        ( \context s (i :: AddTable) -> do
            let opened u = do
                    target <- tableOf s u
                    unless (readWithContract target) $
                        Left (InvalidInput "\"opens\" names a table that does not follow the contract given when it is read: a row has only its contract to open a table with.")
                scheduled asked = do
                    traverse_ (keptBy s "partner_within" [agentKind, HType HType.AgentType, TType TType.Group]) asked.partnerWithin
                    traverse_ (keptBy s "resource_type_within" [resourceTypeKind, TType TType.Group]) asked.resourceTypeWithin
                    when (null asked.columns) (Left noColumn)
                    traverse_ opened asked.opens
                    pure . Table.FromSchedule $
                        Table.ScheduleRows
                            { side = side <$> asked.way
                            , partnerWithin = asked.partnerWithin
                            , resourceTypeWithin = asked.resourceTypeWithin
                            , shown = [Table.ScheduleShown (scheduleColumn c.column) c.heading | c <- asked.columns]
                            , gatheredBy = scheduleColumn <$> asked.gatheredBy
                            , opens = asked.opens
                            }
                processed asked = do
                    present s resourceTypeKind asked.valuedIn
                    traverse_ (present s (HType HType.ProcessType)) asked.type_
                    when (null asked.columns) (Left noColumn)
                    pure . Table.FromProcesses $
                        Table.ProcessRows
                            { valuedIn = asked.valuedIn
                            , under = asked.type_
                            , shown = [Table.ProcessShown (processColumn c.column) c.heading | c <- asked.columns]
                            , gatheredBy = processColumn <$> asked.gatheredBy
                            }
                followed asked = do
                    contract <- case (asked.contract, fromMaybe False asked.contractAtReading) of
                        (Nothing, False) -> Right Table.Every
                        (Just u, False) -> Table.Fixed u <$ found "contract" s.contracts u
                        (Nothing, True) -> Right Table.AtReading
                        (Just _, True) -> Left (InvalidInput "A table follows one \"contract\" or the one given at reading, not both.")
                    when (null asked.columns) (Left noColumn)
                    when (asked.proposedToo == Just True && FollowUp.Status `notElem` map (followUpColumn . (.column)) asked.columns) (Left (InvalidInput "A table with \"proposed_too\" shows the column \"status\": nothing else tells a row that waits for a yes from one that counts."))
                    traverse_ opened asked.opens
                    pure . Table.FromFollowUps $
                        Table.FollowUpRows
                            { contract
                            , side = side <$> asked.way
                            , shown = [Table.FollowUpShown (followUpColumn c.column) c.heading | c <- asked.columns]
                            , gatheredBy = followUpColumn <$> asked.gatheredBy
                            , opens = asked.opens
                            , proposedToo = fromMaybe False asked.proposedToo
                            }
                stated asked = do
                    traverse_ (keptBy s "partner_within" [agentKind, HType HType.AgentType, TType TType.Group]) asked.partnerWithin
                    traverse_ (keptBy s "resource_type_within" [resourceTypeKind, TType TType.Group]) asked.resourceTypeWithin
                    when (null asked.columns) (Left noColumn)
                    pure . Table.FromStatement $
                        Table.StatementRows
                            { side = side <$> asked.way
                            , partnerWithin = asked.partnerWithin
                            , resourceTypeWithin = asked.resourceTypeWithin
                            , openOnly = fromMaybe False asked.openOnly
                            , shown = [Table.StatementShown (statementColumn c.column) c.heading | c <- asked.columns]
                            , gatheredBy = statementColumn <$> asked.gatheredBy
                            }
                stocked asked = do
                    traverse_ (keptBy s "resource_type_within" [resourceTypeKind, TType TType.Group]) asked.resourceTypeWithin
                    traverse_ (present s resourceTypeKind) asked.countedIn
                    when (null asked.columns) (Left noColumn)
                    countedIn <- case (asked.countedIn, fromMaybe False asked.roundUp) of
                        (Just unit, roundUp) -> Right (Just Table.Counted{unit, roundUp})
                        (Nothing, False) -> Right Nothing
                        (Nothing, True) -> Left (InvalidInput "\"round_up\" rounds what \"counted_in\" converts: give \"counted_in\" too, or leave \"round_up\" out.")
                    pure . Table.FromStock $
                        Table.StockRows
                            { resourceTypeWithin = asked.resourceTypeWithin
                            , countedIn
                            , shown = [Table.StockShown (stockColumn c.column) c.heading | c <- asked.columns]
                            , gatheredBy = stockColumn <$> asked.gatheredBy
                            }
                stood asked = do
                    present s agentKind asked.towards
                    when (null asked.columns) (Left noColumn)
                    pure . Table.FromPosition $
                        Table.PositionRows
                            { towards = asked.towards
                            , shown = [Table.PositionShown (positionColumn c.column) c.heading | c <- asked.columns]
                            , gatheredBy = positionColumn <$> asked.gatheredBy
                            }
                passed asked = do
                    traverse_ (keptBy s "resource_type_within" [resourceTypeKind, TType TType.Group]) asked.resourceTypeWithin
                    when (null asked.columns) (Left noColumn)
                    pure . Table.FromMovements $
                        Table.MovementRows
                            { since = case asked.since of
                                StartOfMonth -> Table.StartOfMonth
                                StartOfYear -> Table.StartOfYear
                            , resourceTypeWithin = asked.resourceTypeWithin
                            , shown = [Table.MovementShown (movementColumn c.column) c.heading | c <- asked.columns]
                            }
            -- a table is made from one view
            rows <- case catMaybes [scheduled <$> i.schedule, processed <$> i.processes, followed <$> i.followUps, stated <$> i.statement, stocked <$> i.stock, stood <$> i.position, passed <$> i.movements] of
                [one] -> one
                _ -> Left oneView
            pure [Configured (TableDisplay Table.Table{uuid = derivedUuid context "table", name = i.name, rows})]
        )
  where
    oneView = InvalidInput "A table is made from one view: give \"schedule\", \"processes\", \"follow_ups\", \"statement\", \"stock\", \"position\" or \"movements\", and one only."
    side = \case
        Provides -> Table.Provides
        Receives -> Table.Receives
    noColumn = InvalidInput "A table shows at least one column."

newtype OneTable = OneTable {table :: UUID}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed OneTable

-- | The table of that identifier, or that the journal holds none.
tableOf :: State -> UUID -> Either Refusal Table.Table
tableOf s u = maybe none Right (tableAt s u)
  where
    none = Left (NotFound ("No table has the identifier " <> UUID.toText u <> ": list_tables gives them."))

removeTable :: Operation State
removeTable =
    command
        About
            { name = "remove_table"
            , title = "Take a table back"
            , description = "Take back the \"table\" of that identifier: it is no longer listed nor read. Nothing else changes: a table holds no fact of the business."
            }
        (\_ s (i :: OneTable) -> (\t -> [Unconfigured (TableDisplay t)]) <$> tableOf s i.table)

-- ---------------------------------------------------------------------------
-- Reading the tables
-- ---------------------------------------------------------------------------

newtype ListTables = ListTables {named :: Maybe Text}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed ListTables

data Listed = Listed {id :: UUID, name :: Text, needsContract :: Bool}
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed Listed

newtype ListedTables = ListedTables {tables :: [Listed]}
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed ListedTables

listTables :: Operation State
listTables =
    query
        About
            { name = "list_tables"
            , title = "List the tables shown to a client"
            , description =
                "The tables of the journal, by name, each with its identifier: read one with read_table. \"needs_contract\" says a table follows the contract given when it is read: \
                \read_table wants it in \"with\". \"named\" keeps the tables of that exact name."
            }
        (\_ s (i :: ListTables) -> Right ListedTables{tables = [Listed{id = t.uuid, name = t.name, needsContract = readWithContract t} | t <- Sheet.tables s, all (== t.name) i.named]})

data ReadTable = ReadTable
    { table :: UUID
    , agent :: UUID
    , with :: Maybe UUID
    , asOf :: Maybe Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed ReadTable

-- | A cell: a day, a month written like 2026-05, an item, or an amount with the resource type it is counted in. An empty cell has none of them.
data CellShown = CellShown
    { day :: Maybe Day
    , month :: Maybe Text
    , item :: Maybe Ref
    , amount :: Maybe Scientific
    , unit :: Maybe Ref
    , status :: Maybe StatusShown
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed CellShown

data Total = Total {amount :: Scientific, unit :: Ref}
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed Total

-- | The table a row opens, and the contract to read it with.
data OpenedShown = OpenedShown {table :: UUID, with :: UUID}
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed OpenedShown

data RowShown = RowShown
    { cells :: [CellShown]
    , opens :: Maybe OpenedShown
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed RowShown

data GroupShown = GroupShown
    { by :: Maybe CellShown
    , rows :: [RowShown]
    , totals :: [[Total]]
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed GroupShown

data TableShown = TableShown
    { name :: Text
    , agent :: Ref
    , with :: Maybe Ref
    , headings :: [Text]
    , groups :: [GroupShown]
    , problems :: [Text]
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed TableShown

readTable :: Operation State
readTable =
    query
        About
            { name = "read_table"
            , title = "Read a table for an agent"
            , description =
                "The \"table\" of that identifier, read for one \"agent\", named in the answer: the same table gives each agent its own rows. \
                \\"with\" is the contract a table that list_tables marks \"needs_contract\" is read for, named in the answer too, and is given to no other table. \"headings\" are the client's words for the columns. \
                \\"groups\" holds the rows, gathered by what the table says: \"by\" is the value they share (absent when the table gathers by nothing: its rows are then in one group), \
                \\"rows\" each row with its \"cells\", one per column, and under \"opens\", when it opens one, the \"table\" to read \"with\" that contract, and \"totals\" one list per column: a total for each resource type the column counts, and an empty list for a column of days, \
                \of months or of items, for a price per unit, and for every column of a table that totals nothing. A table that keeps no row has no group. \
                \A cell holds a \"day\", a \"month\" written like 2026-05, an \"item\" with its name, an \"amount\" with the \"unit\" it is counted in, or a \"status\"; an empty cell holds nothing. \
                \A row whose status is \"proposed\" waits for a yes: it is shown by a table made with \"proposed_too\", and no total counts it. Of a contract that waits too, it opens only a table made that way. \
                \\"as_of\" reads the table as of a past day, as the view it is made from does; for a table of movements it is the last day counted, and the day whose month or year the period starts with: \
                \read as of the 10th, a month stops on the 10th. A row kept by a group is kept when its item is in that group on the day read: \
                \\"as_of\", or today. \
                \\"problems\" lists what could not be computed: a row that is missing is named there, never counted as zero, and so is a process whose margin cannot be worked out, \
                \which its total then leaves out."
            }
        ( \context now (i :: ReadTable) -> do
            let s = seenOn i.asOf now
                read_ = fromMaybe (today context) i.asOf
            _ <- found "agent" s.agents i.agent
            asked <- tableOf s i.table
            -- said here as an input that is wrong, where the table itself would say it cannot be computed
            case (readWithContract asked, i.with) of
                (True, Nothing) -> Left (InvalidInput "This table follows the contract given when it is read: give it in \"with\".")
                (False, Just _) -> Left (InvalidInput "This table takes no \"with\": it is read for the agent alone.")
                (True, Just contract) -> void (found "contract" (if showsProposed asked then s else Status.counted s).contracts contract)
                (False, Nothing) -> Right ()
            computed <- first unprocessable (sheet s read_ i.agent i.with asked)
            let cell = \case
                    Blank -> CellShown Nothing Nothing Nothing Nothing Nothing Nothing
                    OnDay d -> CellShown (Just d) Nothing Nothing Nothing Nothing Nothing
                    InMonth m -> CellShown Nothing (Just (T.pack (show m))) Nothing Nothing Nothing Nothing
                    Names kind u -> CellShown Nothing Nothing (Just (ref s kind u)) Nothing Nothing Nothing
                    Counts quantity u -> counted quantity u
                    Rate quantity u -> counted quantity u
                    Stands status -> CellShown Nothing Nothing Nothing Nothing Nothing (Just (statusShown status))
                counted quantity u = CellShown Nothing Nothing Nothing (Just (shown quantity)) (Just (ref s resourceTypeKind u)) Nothing
            pure
                TableShown
                    { name = computed.name
                    , agent = ref s agentKind i.agent
                    , with = ref s contractKind <$> i.with
                    , headings = computed.headings
                    , groups =
                        [ GroupShown
                            { by = cell <$> g.by
                            , rows = [RowShown{cells = map cell row.cells, opens = (\o -> OpenedShown{table = o.table, with = o.with}) <$> row.opens} | row <- g.rows]
                            , totals = map (map (\(u, quantity) -> Total{amount = shown quantity, unit = ref s resourceTypeKind u})) g.totals
                            }
                        | g <- computed.gathered
                        ]
                    , problems = map describe computed.problems <> [(ref s kind u).name <> ": " <> why | (kind, u, why) <- computed.unread]
                    }
        )
