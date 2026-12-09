module Service (Service (..)) where

import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Data (Data)
import GHC.Generics (Generic)
import Json (taggedOptions)

-- | The places a message goes through, written in its visit trail.
data Service
    = Front
    | Studio
    | Dumb
    | Store
    | Ident
    | Gateway
    | Rules
    deriving (Generic, Data, Show, Eq, Ord)

instance FromJSON Service where
    parseJSON = genericParseJSON taggedOptions

instance ToJSON Service where
    toJSON = genericToJSON taggedOptions
