{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE LambdaCase #-}

{- | The columns of a table made from what an agent received and handed
over, as an operation names them. They are in a module of their own: one
bears the name of a column of the schedule.
-}
module Gateway.Catalogue.MovementColumn (
    MovementColumn (..),
    movementColumn,
) where

import Configuration.Table.MovementColumn qualified as Table
import Data.Aeson (FromJSON)
import GHC.Generics (Generic)
import Gateway.Operation (Closed (..), ToSchema)

data MovementColumn = ResourceType | Received | Provided
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed MovementColumn

movementColumn :: MovementColumn -> Table.MovementColumn
movementColumn = \case
    ResourceType -> Table.ResourceType
    Received -> Table.Received
    Provided -> Table.Provided
