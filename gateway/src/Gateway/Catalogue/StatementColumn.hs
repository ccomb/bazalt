{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE LambdaCase #-}

{- | The columns of a table made from a statement, as an operation names
them. They are in a module of their own: some bear the names of columns of
the schedule.
-}
module Gateway.Catalogue.StatementColumn (
    StatementColumn (..),
    statementColumn,
) where

import Configuration.Table.StatementColumn qualified as Table
import Data.Aeson (FromJSON)
import GHC.Generics (Generic)
import Gateway.Operation (Closed (..), ToSchema)

data StatementColumn = Provider | Receiver | Partner | ResourceType | Promised | Settled | Remaining | Unpromised
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed StatementColumn

statementColumn :: StatementColumn -> Table.StatementColumn
statementColumn = \case
    Provider -> Table.Provider
    Receiver -> Table.Receiver
    Partner -> Table.Partner
    ResourceType -> Table.ResourceType
    Promised -> Table.Promised
    Settled -> Table.Settled
    Remaining -> Table.Remaining
    Unpromised -> Table.Unpromised
