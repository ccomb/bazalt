{- | The columns of a table made from what an agent received and handed
over. They are in a module of their own: one bears the name of a column of
the schedule.
-}
module Configuration.Table.MovementColumn where

import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Data (Data)
import GHC.Generics (Generic)
import Json (taggedOptions)

data MovementColumn
    = ResourceType
    | Received
    | Provided
    deriving (Generic, Data, Show, Eq, Ord, Enum, Bounded)

instance FromJSON MovementColumn where parseJSON = genericParseJSON taggedOptions
instance ToJSON MovementColumn where toJSON = genericToJSON taggedOptions
