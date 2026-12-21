module RoutingSpec (spec) where

import Arbitrary ()
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.Text qualified as T
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Message (Message (..), messageId, setFlow)
import MessageFlow (MessageFlow (..))
import Metadata (Metadata (..))
import Payload (Connection (..), Payload (..), Role (..), kindOf)
import Routing (State (..), emptyState, receives, recipients, syncBack, update)
import Service (Service (Front))
import Test.Hspec (Spec, describe, it, shouldBe, shouldSatisfy)
import Test.Hspec.QuickCheck (prop)
import Test.QuickCheck ((===))

spec :: Spec
spec = describe "Routing" $ do
    describe "a new message" $ do
        it "goes to every interface but the one it came from, and to the processor of its kind" $
            recipients "screen" connected agentGone `shouldBe` Set.fromList ["gateway", "agents"]
        prop "is never sent back to where it came from" $ \(msg :: Message) (roles :: Map Int Role) sender ->
            recipients sender roles msg `shouldSatisfy` Set.notMember sender
        prop "reaches an interface whatever it carries and whatever its flow" $ \(msg :: Message) ->
            receives Interface msg
        it "reaches a processor only as a request of a kind it handles" $ do
            receives agentsOnly agentGone `shouldBe` True
            receives agentsOnly eventGone `shouldBe` False
            receives agentsOnly (setFlow Processed agentGone) `shouldBe` False
            receives agentsOnly (setFlow refused agentGone) `shouldBe` False
    describe "an answer" $ do
        it "reaches every interface and no processor when it is a refusal" $
            recipients "agents" connected (setFlow refused agentGone) `shouldBe` Set.fromList ["screen", "gateway"]
        it "closes the pending request and is known, when it is a refusal as when it is Processed" $ do
            pending (update emptyState agentGone) `shouldBe` Map.singleton (number 1) agentGone
            mapM_
                ( \answer -> do
                    let answered = foldl update emptyState [agentGone, setFlow answer agentGone]
                    pending answered `shouldBe` Map.empty
                    known answered `shouldBe` Set.fromList [(number 1, Requested), (number 1, answer)]
                )
                [Processed, refused]
    describe "sync-back" $ do
        it "gives an interface the whole journal, oldest first, minus what it holds" $ do
            syncBack (holding Interface []) history `shouldBe` facts
            syncBack (holding Interface [agentGone, eventGone]) history `shouldBe` [setFlow Processed agentGone, setFlow refused eventGone]
        it "gives a processor only the messages of its kinds, whatever their flow" $ do
            syncBack (holding agentsOnly []) history `shouldBe` [agentGone, setFlow Processed agentGone]
            syncBack (holding agentsOnly [agentGone]) history `shouldBe` [setFlow Processed agentGone]
        prop "gives nothing to a connection that holds everything" $ \(msgs :: [Message]) (r :: Role) ->
            syncBack (holding r msgs) (foldl update emptyState msgs) === []
  where
    connected = Map.fromList [("screen", Interface), ("gateway", Interface), ("agents", agentsOnly), ("events", eventsOnly)]
    agentsOnly = Processor (Set.singleton (kindOf (load agentGone)))
    eventsOnly = Processor (Set.singleton (kindOf (load eventGone)))
    agentGone = request 1 (RemovedAgent (number 1))
    eventGone = request 2 (RemovedEvent (number 2))
    refused = Error (T.pack "refused: this event has already been counted")
    facts = [agentGone, eventGone, setFlow Processed agentGone, setFlow refused eventGone]
    history = foldl update emptyState facts

request :: Int -> Payload -> Message
request n = Message Metadata{uuid = number n, when = 0, from = [Front], flow = Requested, author = Nothing, status = Nothing}

number :: Int -> UUID
number = UUID.fromWords 0 0 0 . fromIntegral

holding :: Role -> [Message] -> Connection
holding r msgs = Connection{lastMessageTime = 0, uuids = Set.fromList (messageId <$> msgs), role = r}
