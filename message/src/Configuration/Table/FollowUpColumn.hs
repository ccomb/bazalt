{- | The columns of a table of follow-ups. They are in a module of their own:
some bear the names of columns of the schedule.
-}
module Configuration.Table.FollowUpColumn where

import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Data (Data)
import GHC.Generics (Generic)
import Json (taggedOptions)

data FollowUpColumn
    = Due
    | Contract
    | Provider
    | Receiver
    | Partner
    | Resource
    | ResourceType
    | Promised
    | Called
    | Fulfilled
    | LeftToCall
    | LeftToFulfil
    | -- | whether the row waits for a yes (ADR 0035)
      Status
    deriving (Generic, Data, Show, Eq, Ord, Enum, Bounded)

instance FromJSON FollowUpColumn where parseJSON = genericParseJSON taggedOptions
instance ToJSON FollowUpColumn where toJSON = genericToJSON taggedOptions
