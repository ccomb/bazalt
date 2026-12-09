module Value.Value where

import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Data (Data)
import Data.Text (Text)
import Data.Time.Clock.POSIX (POSIXTime)
import Data.UUID (UUID)
import Expression (Expression)
import GHC.Generics (Generic)
import Json (taggedOptions)
import Type (Type)

data Value = Value
    { what :: Type
    , for :: UUID
    , name :: Text
    , expr :: Expression
    , since :: POSIXTime
    -- ^ The instant the value holds from, until a later one of the same name on the same item. Zero says from the beginning.
    }
    deriving (Generic, Data, Show, Eq, Ord)

instance FromJSON Value where
    parseJSON = genericParseJSON taggedOptions

instance ToJSON Value where
    toJSON = genericToJSON taggedOptions
