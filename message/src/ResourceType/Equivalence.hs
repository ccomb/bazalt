module ResourceType.Equivalence where

import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Data (Data)
import Data.Time.Clock.POSIX (POSIXTime)
import Data.UUID (UUID)
import GHC.Generics (Generic)
import Json (taggedOptions)

{- | What one unit of a resource type is worth in another, from a date on:
an exchange rate, a physical equivalence. It holds until a later one between
the same two types. It names no agent: a journal holds one rate between two
types at a time, so the price list of one seller among several is not said
this way yet.
-}
data Equivalence = Equivalence
    { from :: UUID
    , to :: UUID
    , factor :: Rational
    -- ^ One unit of @from@ is worth this many units of @to@.
    , since :: POSIXTime
    }
    deriving (Generic, Data, Show, Eq, Ord)

instance FromJSON Equivalence where
    parseJSON = genericParseJSON taggedOptions

instance ToJSON Equivalence where
    toJSON = genericToJSON taggedOptions
