{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE LambdaCase #-}

{- | The columns of a table of follow-ups, as an operation names them. They
are in a module of their own: some bear the names of columns of the schedule.
-}
module Gateway.Catalogue.FollowUpColumn (
    FollowUpColumn (..),
    followUpColumn,
) where

import Configuration.Table.FollowUpColumn qualified as Table
import Data.Aeson (FromJSON)
import GHC.Generics (Generic)
import Gateway.Operation (Closed (..), ToSchema)

data FollowUpColumn = Due | Contract | Provider | Receiver | Partner | Resource | ResourceType | Promised | Called | Fulfilled | LeftToCall | LeftToFulfil | Status
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed FollowUpColumn

followUpColumn :: FollowUpColumn -> Table.FollowUpColumn
followUpColumn = \case
    Due -> Table.Due
    Contract -> Table.Contract
    Provider -> Table.Provider
    Receiver -> Table.Receiver
    Partner -> Table.Partner
    Resource -> Table.Resource
    ResourceType -> Table.ResourceType
    Promised -> Table.Promised
    Called -> Table.Called
    Fulfilled -> Table.Fulfilled
    LeftToCall -> Table.LeftToCall
    LeftToFulfil -> Table.LeftToFulfil
    Status -> Table.Status
