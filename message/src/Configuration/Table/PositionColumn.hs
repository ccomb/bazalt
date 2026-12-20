{- | The columns of a table made from the position of an agent towards
another. They are in a module of their own: one bears the name of a column
of the schedule.
-}
module Configuration.Table.PositionColumn where

import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Data (Data)
import GHC.Generics (Generic)
import Json (taggedOptions)

data PositionColumn
    = Month
    | ResourceType
    | Owes
    | IsOwed
    | Balance
    deriving (Generic, Data, Show, Eq, Ord, Enum, Bounded)

instance FromJSON PositionColumn where parseJSON = genericParseJSON taggedOptions
instance ToJSON PositionColumn where toJSON = genericToJSON taggedOptions
