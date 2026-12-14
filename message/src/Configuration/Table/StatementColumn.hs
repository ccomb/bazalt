{- | The columns of a table made from a statement. They are in a module of
their own: some bear the names of columns of the schedule.
-}
module Configuration.Table.StatementColumn where

import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Data (Data)
import GHC.Generics (Generic)
import Json (taggedOptions)

data StatementColumn
    = Provider
    | Receiver
    | Partner
    | ResourceType
    | Promised
    | Settled
    | Remaining
    | Unpromised
    deriving (Generic, Data, Show, Eq, Ord, Enum, Bounded)

instance FromJSON StatementColumn where parseJSON = genericParseJSON taggedOptions
instance ToJSON StatementColumn where toJSON = genericToJSON taggedOptions
