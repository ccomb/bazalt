module ContractType.ContractType where

import ContractType.Term (Reach, Term)
import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Data (Data)
import Data.UUID (UUID)
import GHC.Generics (Generic)
import Hierarchy.Type qualified as HType
import Json (taggedOptions)

data ContractType = ContractType
    { what :: HType.Type
    , uuid :: UUID
    , parent :: Maybe UUID
    , terms :: [Term]
    , reach :: Reach
    }
    deriving (Generic, Data, Show, Eq, Ord)

instance FromJSON ContractType where
    parseJSON = genericParseJSON taggedOptions

instance ToJSON ContractType where
    toJSON = genericToJSON taggedOptions
