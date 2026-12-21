{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE OverloadedRecordDot #-}

{- | A table shown to a client (ADR 0034): a view of the engine, the rows of
it that are kept, its columns under the headings of the client, and what
the rows are gathered by. The views a table can be made from and the
columns of each are closed: a table names no view and no column that does
not exist. It shows at least one column.
-}
module Configuration.Table where

import Configuration.Table.FollowUpColumn (FollowUpColumn)
import Configuration.Table.FollowUpColumn qualified as FollowUpColumn
import Configuration.Table.MovementColumn (MovementColumn)
import Configuration.Table.PositionColumn (PositionColumn)
import Configuration.Table.StatementColumn (StatementColumn)
import Configuration.Table.StockColumn (StockColumn)
import Control.Monad ((>=>))
import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Aeson.Types (Parser)
import Data.Data (Data)
import Data.Text (Text)
import Data.UUID (UUID)
import GHC.Generics (Generic)
import Json (taggedOptions)

data Table = Table
    { uuid :: UUID
    , name :: Text
    , rows :: Rows
    }
    deriving (Generic, Data, Show, Eq, Ord)

-- | The view a table is made from, with what it keeps and shows of it.
data Rows
    = FromSchedule {schedule :: ScheduleRows}
    | FromProcesses {processes :: ProcessRows}
    | FromFollowUps {followUps :: FollowUpRows}
    | FromStatement {statement :: StatementRows}
    | FromStock {stock :: StockRows}
    | FromPosition {position :: PositionRows}
    | FromMovements {movements :: MovementRows}
    deriving (Generic, Data, Show, Eq, Ord)

-- | What the agent a table is read for does in a row.
data Side = Provides | Receives
    deriving (Generic, Data, Show, Eq, Ord, Enum, Bounded)

{- | What falls due between the agent the table is read for and the others.
The partner of a row is its other party.
-}
data ScheduleRows = ScheduleRows
    { side :: Maybe Side
    -- ^ Only what the agent provides, or only what it receives.
    , partnerWithin :: Maybe UUID
    -- ^ Only the rows whose partner is of this type, or in this group.
    , resourceTypeWithin :: Maybe UUID
    -- ^ Only the rows whose resource type is this one, below it, or in this group.
    , shown :: [ScheduleShown]
    , gatheredBy :: Maybe ScheduleColumn
    , opens :: Maybe UUID
    -- ^ The table a row opens, read with the contract of the row: one that follows the contract given when it is read.
    }
    deriving (Generic, Data, Show, Eq, Ord)

data ScheduleShown = ScheduleShown {column :: ScheduleColumn, heading :: Text}
    deriving (Generic, Data, Show, Eq, Ord)

data ScheduleColumn
    = Due
    | Provider
    | Receiver
    | Partner
    | ResourceType
    | Amount
    | Settled
    | Remaining
    | Contract
    deriving (Generic, Data, Show, Eq, Ord, Enum, Bounded)

-- | What each process cost the agent the table is read for and brought it.
data ProcessRows = ProcessRows
    { valuedIn :: UUID
    -- ^ The resource type, a currency, every value is counted in.
    , under :: Maybe UUID
    -- ^ Only the processes of this process type, or of a type below it.
    , shown :: [ProcessShown]
    , gatheredBy :: Maybe ProcessColumn
    }
    deriving (Generic, Data, Show, Eq, Ord)

data ProcessShown = ProcessShown {column :: ProcessColumn, heading :: Text}
    deriving (Generic, Data, Show, Eq, Ord)

data ProcessColumn
    = Process
    | Cost
    | Revenue
    | SoldItem
    | Bought
    | UnitCost
    | SoldQuantity
    | CostOfSold
    | Margin
    deriving (Generic, Data, Show, Eq, Ord, Enum, Bounded)

{- | Where each commitment entered on its own stands, among those the agent
the table is read for provides or receives: what it promises, what was called
on it and what was fulfilled.
-}
data FollowUpRows = FollowUpRows
    { contract :: Asked
    -- ^ The contract whose clauses are followed.
    , side :: Maybe Side
    -- ^ Only what the agent provides, or only what it receives.
    , shown :: [FollowUpShown]
    , gatheredBy :: Maybe FollowUpColumn
    , opens :: Maybe UUID
    -- ^ The table a row opens, read with the contract of the row: one that follows the contract given when it is read.
    , proposedToo :: Bool
    -- ^ Also the commitments that wait for a yes (ADR 0035), which no total counts: the table then shows their status.
    }
    deriving (Generic, Data, Show, Eq, Ord)

data FollowUpShown = FollowUpShown {column :: FollowUpColumn, heading :: Text}
    deriving (Generic, Data, Show, Eq, Ord)

{- | What the agent the table is read for and each other agent owe each
other, one row per partner, resource type and way: the schedule added up,
with what was handed over beyond any promise.
-}
data StatementRows = StatementRows
    { side :: Maybe Side
    -- ^ Only what the agent provides, or only what it receives.
    , partnerWithin :: Maybe UUID
    -- ^ Only the rows whose other agent is this one, is of this agent type or is in this group.
    , resourceTypeWithin :: Maybe UUID
    -- ^ Only the rows counted in this resource type, in one below it or in one of this group.
    , openOnly :: Bool
    -- ^ Only the rows with something left or handed over beyond any promise.
    , shown :: [StatementShown]
    , gatheredBy :: Maybe StatementColumn
    }
    deriving (Generic, Data, Show, Eq, Ord)

data StatementShown = StatementShown {column :: StatementColumn, heading :: Text}
    deriving (Generic, Data, Show, Eq, Ord)

{- | What the agent the table is read for owns and what it holds, one row per
thing counted: a resource followed on its own, or a resource type. Money is
counted like the rest: what the agent received minus what it paid.
-}
data StockRows = StockRows
    { resourceTypeWithin :: Maybe UUID
    -- ^ Only the rows counted in this resource type, in one below it or in one of this group, and the lots of this group.
    , countedIn :: Maybe Counted
    -- ^ What every figure is converted into; without it each row is counted in its own resource type.
    , shown :: [StockShown]
    , gatheredBy :: Maybe StockColumn
    }
    deriving (Generic, Data, Show, Eq, Ord)

{- | What figures are converted into, through the equivalences of the day
they are read: kilos into pallets.
-}
data Counted = Counted
    { unit :: UUID
    -- ^ The resource type every figure is counted in.
    , roundUp :: Bool
    -- ^ Whether a started unit counts as a whole one, row by row.
    }
    deriving (Generic, Data, Show, Eq, Ord)

data StockShown = StockShown {column :: StockColumn, heading :: Text}
    deriving (Generic, Data, Show, Eq, Ord)

{- | Where the agent the table is read for stands towards another one, for the
commitments that terms create: one row per month in which they arose and per
resource type. Towards a State, this is the tax of each month.
-}
data PositionRows = PositionRows
    { towards :: UUID
    -- ^ The other agent: a State for its taxes.
    , shown :: [PositionShown]
    , gatheredBy :: Maybe PositionColumn
    }
    deriving (Generic, Data, Show, Eq, Ord)

data PositionShown = PositionShown {column :: PositionColumn, heading :: Text}
    deriving (Generic, Data, Show, Eq, Ord)

{- | What the agent the table is read for received and what it handed over,
each added up on its own, from the start of a period through the day the
table is read: one row per resource type.
-}
data MovementRows = MovementRows
    { since :: Since
    , resourceTypeWithin :: Maybe UUID
    -- ^ Only the rows counted in this resource type, in one below it or in one of this group.
    , shown :: [MovementShown]
    }
    deriving (Generic, Data, Show, Eq, Ord)

data MovementShown = MovementShown {column :: MovementColumn, heading :: Text}
    deriving (Generic, Data, Show, Eq, Ord)

{- | The first day a table of movements counts from, said from the day it is
read: a day written in the table would be out of date the month after.
-}
data Since = StartOfMonth | StartOfYear
    deriving (Generic, Data, Show, Eq, Ord, Enum, Bounded)

{- | Where what a view is asked with comes from: nothing is asked and every
row is kept, or the table fixes it, or whoever reads the table gives it.
-}
data Asked
    = Every
    | Fixed {value :: UUID}
    | AtReading
    deriving (Generic, Data, Show, Eq, Ord)

-- | A table with no column shows nothing: it is not read.
someColumn :: [a] -> Parser ()
someColumn shown
    | null shown = fail "a table shows at least one column"
    | otherwise = pure ()

-- | A table that shows what waits for a yes says so on each row: nothing else tells such a row from one that counts.
told :: FollowUpRows -> Parser ()
told rows
    | rows.proposedToo && FollowUpColumn.Status `notElem` map (.column) rows.shown = fail "a table that shows what is proposed shows the status of its rows"
    | otherwise = pure ()

instance FromJSON Table where parseJSON = genericParseJSON taggedOptions
instance ToJSON Table where toJSON = genericToJSON taggedOptions
instance FromJSON Rows where parseJSON = genericParseJSON taggedOptions
instance ToJSON Rows where toJSON = genericToJSON taggedOptions
instance FromJSON Side where parseJSON = genericParseJSON taggedOptions
instance ToJSON Side where toJSON = genericToJSON taggedOptions
instance FromJSON ScheduleRows where parseJSON = genericParseJSON taggedOptions >=> \rows -> rows <$ someColumn rows.shown
instance ToJSON ScheduleRows where toJSON = genericToJSON taggedOptions
instance FromJSON ScheduleShown where parseJSON = genericParseJSON taggedOptions
instance ToJSON ScheduleShown where toJSON = genericToJSON taggedOptions
instance FromJSON ScheduleColumn where parseJSON = genericParseJSON taggedOptions
instance ToJSON ScheduleColumn where toJSON = genericToJSON taggedOptions
instance FromJSON ProcessRows where parseJSON = genericParseJSON taggedOptions >=> \rows -> rows <$ someColumn rows.shown
instance ToJSON ProcessRows where toJSON = genericToJSON taggedOptions
instance FromJSON ProcessShown where parseJSON = genericParseJSON taggedOptions
instance ToJSON ProcessShown where toJSON = genericToJSON taggedOptions
instance FromJSON ProcessColumn where parseJSON = genericParseJSON taggedOptions
instance ToJSON ProcessColumn where toJSON = genericToJSON taggedOptions
instance FromJSON FollowUpRows where parseJSON = genericParseJSON taggedOptions >=> \rows -> rows <$ someColumn rows.shown <* told rows
instance FromJSON StatementRows where parseJSON = genericParseJSON taggedOptions >=> \rows -> rows <$ someColumn rows.shown
instance ToJSON FollowUpRows where toJSON = genericToJSON taggedOptions
instance ToJSON StatementRows where toJSON = genericToJSON taggedOptions
instance FromJSON FollowUpShown where parseJSON = genericParseJSON taggedOptions
instance FromJSON StatementShown where parseJSON = genericParseJSON taggedOptions
instance ToJSON FollowUpShown where toJSON = genericToJSON taggedOptions
instance ToJSON StatementShown where toJSON = genericToJSON taggedOptions
instance FromJSON StockRows where parseJSON = genericParseJSON taggedOptions >=> \rows -> rows <$ someColumn rows.shown
instance ToJSON StockRows where toJSON = genericToJSON taggedOptions
instance FromJSON Counted where parseJSON = genericParseJSON taggedOptions
instance ToJSON Counted where toJSON = genericToJSON taggedOptions
instance FromJSON StockShown where parseJSON = genericParseJSON taggedOptions
instance ToJSON StockShown where toJSON = genericToJSON taggedOptions
instance FromJSON PositionRows where parseJSON = genericParseJSON taggedOptions >=> \rows -> rows <$ someColumn rows.shown
instance ToJSON PositionRows where toJSON = genericToJSON taggedOptions
instance FromJSON PositionShown where parseJSON = genericParseJSON taggedOptions
instance ToJSON PositionShown where toJSON = genericToJSON taggedOptions
instance FromJSON MovementRows where parseJSON = genericParseJSON taggedOptions >=> \rows -> rows <$ someColumn rows.shown
instance ToJSON MovementRows where toJSON = genericToJSON taggedOptions
instance FromJSON MovementShown where parseJSON = genericParseJSON taggedOptions
instance ToJSON MovementShown where toJSON = genericToJSON taggedOptions
instance FromJSON Since where parseJSON = genericParseJSON taggedOptions
instance ToJSON Since where toJSON = genericToJSON taggedOptions
instance FromJSON Asked where parseJSON = genericParseJSON taggedOptions
instance ToJSON Asked where toJSON = genericToJSON taggedOptions
