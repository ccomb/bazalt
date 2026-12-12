module Configuration where

import Configuration.Table (Table)
import Configuration.Zone (Zone)
import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Json (taggedOptions)

import Configuration.Zone.Fragment (Fragment)
import Data.Data (Data)
import Data.UUID (UUID)
import GHC.Generics (Generic)
import Hierarchy.Type qualified as HType
import Scope (Scope)

data Configuration
    = -- the list of identifier types to display on each zone
      ZoneDisplay {zone :: Zone, fragments :: [Fragment], scope :: Scope}
    | MenuDisplay {what :: HType.Type, uuid :: UUID, isMenu :: Bool}
    | -- a table shown to a client, in its own words (ADR 0034)
      TableDisplay {table :: Table}
    deriving (Generic, Data, Show, Eq, Ord)

instance FromJSON Configuration where
    parseJSON = genericParseJSON taggedOptions

instance ToJSON Configuration where
    toJSON = genericToJSON taggedOptions
