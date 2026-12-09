module EventType.EventType where

import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Data (Data)
import Data.UUID (UUID)
import Expression (Expression)
import GHC.Generics (Generic)
import Hierarchy.Type qualified as HType
import Json (taggedOptions)
import Scope (Scope)

data EventType = EventType
    { what :: HType.Type
    , uuid :: UUID
    , parent :: Maybe UUID
    , providers :: Scope
    , receivers :: Scope
    , resources :: Scope
    , createResource :: Bool
    , qty :: Expression
    , transfers :: Transfer
    }
    deriving (Generic, Data, Show, Eq, Ord)

{- | What the events of a type hand over (ADR 0021): the rights on a
resource, or the resource itself. What an agent owns and what it holds are
two balances.
-}
data Transfer
    = Rights
    | Control
    deriving (Generic, Data, Show, Eq, Ord)

instance FromJSON Transfer where
    parseJSON = genericParseJSON taggedOptions

instance ToJSON Transfer where
    toJSON = genericToJSON taggedOptions

instance FromJSON EventType where
    parseJSON = genericParseJSON taggedOptions

instance ToJSON EventType where
    toJSON = genericToJSON taggedOptions
