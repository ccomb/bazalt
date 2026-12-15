{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE LambdaCase #-}

{- | The columns of a table made from the stock of an agent, as an operation
names them. They are in a module of their own: one bears the name of a
column of the schedule.
-}
module Gateway.Catalogue.StockColumn (
    StockColumn (..),
    stockColumn,
) where

import Configuration.Table.StockColumn qualified as Table
import Data.Aeson (FromJSON)
import GHC.Generics (Generic)
import Gateway.Operation (Closed (..), ToSchema)

data StockColumn = Resource | ResourceType | Owns | Holds
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed StockColumn

stockColumn :: StockColumn -> Table.StockColumn
stockColumn = \case
    Resource -> Table.Resource
    ResourceType -> Table.ResourceType
    Owns -> Table.Owns
    Holds -> Table.Holds
