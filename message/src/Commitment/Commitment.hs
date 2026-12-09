module Commitment.Commitment where

import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Data (Data)
import Data.Time.Clock.POSIX (POSIXTime)
import Data.UUID (UUID)
import Expression (Expression)
import Flow (Flow)
import GHC.Generics (Generic)
import Json (taggedOptions)
import Typed.Type qualified as TType

data Commitment = Commitment
    { what :: TType.Type
    , uuid :: UUID
    , when :: POSIXTime
    -- ^ The date it is due.
    , agreed :: POSIXTime
    -- ^ The date it was agreed on: payment terms such as "on order" start from it.
    , qty :: Expression
    , type_ :: UUID
    , provider :: UUID
    , receiver :: UUID
    , flow :: Flow
    , contract :: Maybe UUID
    -- ^ The contract it is a clause of.
    , inReturnFor :: Maybe UUID
    {- ^ The commitment it is given in return for. Said on one side of the
    pair only; the agreed price is the ratio of the two quantities (ADR 0022).
    -}
    , within :: Maybe UUID
    -- ^ The broader commitment it is made within: a call within a volume (ADR 0026).
    }
    deriving (Generic, Data, Show, Eq, Ord)

instance FromJSON Commitment where
    parseJSON = genericParseJSON taggedOptions

instance ToJSON Commitment where
    toJSON = genericToJSON taggedOptions
