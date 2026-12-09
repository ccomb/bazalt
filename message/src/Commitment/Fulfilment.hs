module Commitment.Fulfilment where

import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Data (Data)
import Data.UUID (UUID)
import GHC.Generics (Generic)
import Json (taggedOptions)

{- | An event fulfils a commitment for a quantity (ADR 0022). One event can
fulfil several commitments, and a commitment be fulfilled by several events.
-}
data Fulfilment = Fulfilment
    { event :: UUID
    , commitment :: UUID
    , qty :: Rational
    }
    deriving (Generic, Data, Show, Eq, Ord)

instance FromJSON Fulfilment where
    parseJSON = genericParseJSON taggedOptions

instance ToJSON Fulfilment where
    toJSON = genericToJSON taggedOptions
