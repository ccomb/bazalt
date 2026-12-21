module Status where

import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Data (Data)
import Data.UUID (UUID)
import GHC.Generics (Generic)
import Json (taggedOptions)

{- | The status an event, a commitment or a contract is born with (ADR 0035),
said by the message that enters it.
-}
data Born
    = -- | entered, and not approved by a person yet
      Proposed
    | -- | entered to count without waiting for a person
      Auto
    deriving (Generic, Data, Show, Eq, Ord, Enum, Bounded)

-- | What a person answers afterwards.
data Answer
    = -- | approved by a person
      Validated
    | -- | refused by a person
      Cancelled
    deriving (Generic, Data, Show, Eq, Ord, Enum, Bounded)

{- | Whether an event, a commitment or a contract counts: what is proposed
waits for a yes, what is cancelled got a no, and both stay in the journal
without being counted. An item that has no status counts.
-}
data Status = Born Born | Answered Answer
    deriving (Show, Eq, Ord)

-- | The answer a person gives about an item, from this fact on.
data Mark = Mark
    { item :: UUID
    , status :: Answer
    }
    deriving (Generic, Data, Show, Eq, Ord)

-- | Whether the views count an item at that status.
counts :: Status -> Bool
counts (Born Proposed) = False
counts (Born Auto) = True
counts (Answered Validated) = True
counts (Answered Cancelled) = False

instance FromJSON Born where parseJSON = genericParseJSON taggedOptions
instance ToJSON Born where toJSON = genericToJSON taggedOptions
instance FromJSON Answer where parseJSON = genericParseJSON taggedOptions
instance ToJSON Answer where toJSON = genericToJSON taggedOptions
instance FromJSON Mark where parseJSON = genericParseJSON taggedOptions
instance ToJSON Mark where toJSON = genericToJSON taggedOptions
