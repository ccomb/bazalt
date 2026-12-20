{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE LambdaCase #-}

{- | The columns of a table made from the position of an agent towards
another, as an operation names them. They are in a module of their own: one
bears the name of a column of the schedule.
-}
module Gateway.Catalogue.PositionColumn (
    PositionColumn (..),
    positionColumn,
) where

import Configuration.Table.PositionColumn qualified as Table
import Data.Aeson (FromJSON)
import GHC.Generics (Generic)
import Gateway.Operation (Closed (..), ToSchema)

data PositionColumn = Month | ResourceType | Owes | IsOwed | Balance
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed PositionColumn

positionColumn :: PositionColumn -> Table.PositionColumn
positionColumn = \case
    Month -> Table.Month
    ResourceType -> Table.ResourceType
    Owes -> Table.Owes
    IsOwed -> Table.IsOwed
    Balance -> Table.Balance
