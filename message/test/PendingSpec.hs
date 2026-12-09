module PendingSpec (spec) where

import Arbitrary ()
import Data.Text (Text)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Message (Message (..), Pending, oldestFirst, setFlow, trackPending)
import MessageFlow (MessageFlow (..))
import Metadata (Metadata (..))
import Test.Hspec (Spec, describe)
import Test.Hspec.QuickCheck (prop)
import Test.QuickCheck ((===))

spec :: Spec
spec = describe "Pending requests" $ do
    prop "a request waits for its answer" $ \(m :: Message) ->
        length (requested m) === 1
    prop "Processed closes it" $ \(m :: Message) ->
        trackPending (setFlow Processed m) (requested m) === mempty
    prop "Error closes it too" $ \(m :: Message) (reason :: Text) ->
        trackPending (setFlow (Error reason) m) (requested m) === mempty
    prop "the request made first comes back first, even under the greater uuid" $ \(a :: Message) (b :: Message) ->
        let earlier = made 1 greater a
            later = made 2 lesser b
         in oldestFirst (waiting [later, earlier]) === [earlier, later]
    prop "two requests of the same instant come back in the order of their uuids" $ \(a :: Message) (b :: Message) ->
        let one = made 1 lesser a
            other = made 1 greater b
         in oldestFirst (waiting [other, one]) === [one, other]

requested :: Message -> Pending
requested m = trackPending (setFlow Requested m) mempty

waiting :: [Message] -> Pending
waiting = foldr trackPending mempty

-- | A request made at this instant, under this uuid.
made :: Integer -> UUID -> Message -> Message
made instant name (Message m p) = Message m{when = fromInteger instant, uuid = name, flow = Requested} p

lesser, greater :: UUID
lesser = UUID.fromWords 0 0 0 1
greater = UUID.fromWords 0 0 0 2
