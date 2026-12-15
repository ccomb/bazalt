{- | The columns of a table made from the stock of an agent. They are in a
module of their own: one bears the name of a column of the schedule.
-}
module Configuration.Table.StockColumn where

import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Data (Data)
import GHC.Generics (Generic)
import Json (taggedOptions)

data StockColumn
    = Resource
    | ResourceType
    | Owns
    | Holds
    deriving (Generic, Data, Show, Eq, Ord, Enum, Bounded)

instance FromJSON StockColumn where parseJSON = genericParseJSON taggedOptions
instance ToJSON StockColumn where toJSON = genericToJSON taggedOptions
