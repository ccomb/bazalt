{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

-- | The operations of Bazalt, called as a client would, from an empty journal.
module CatalogueSpec (spec) where

import AgentType.AgentType (AgentType (..))
import Data.Aeson (Value (..), object, toJSON, (.=))
import Data.Aeson.Key (Key)
import Data.Aeson.KeyMap qualified as KM
import Data.Aeson.Types (Pair, parseJSON, parseMaybe)
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Data.UUID qualified as UUID
import Gateway.Catalogue (catalogue)
import Gateway.Engine (Answer (..), Engine, execute, inMemoryEngine, newContext)
import Gateway.Operation (Outcome (..), Refusal (..), Registry, findOperation)
import Hierarchy.Type qualified as HType
import Payload (Connection (..), Payload (AddedAgentType, InitiatedConnection), Role (Processor))
import Rea.State (State, apply)
import Rea.State qualified as State
import Test.Hspec

spec :: Spec
spec = describe "the operations of Bazalt" $ do
    it "write facts as the journal stores them, and list what they add under its kind" $ do
        d <- desk
        written <- write d "write_facts" ["facts" .= [toJSON growers]]
        agentTypes <- rowsAt ["items"] <$> ask d "list_items" ["kind" .= ("agent_type" :: Text)]
        agents <- rowsAt ["items"] <$> ask d "list_items" ["kind" .= ("agent" :: Text)]
        written `shouldBe` [growers]
        -- no display is configured: the item is named by its identifier, and has no parent
        (agentTypes, agents) `shouldBe` ([object ["id" .= UUID.nil, "name" .= UUID.toText UUID.nil]], [])

    it "refuse a fact the journal could not read, and write nothing" $ do
        d <- desk
        refusal <- refused d "write_facts" ["facts" .= [toJSON growers, object ["what" .= ("AddedAgentType" :: Text)]]]
        agentTypes <- rowsAt ["items"] <$> ask d "list_items" ["kind" .= ("agent_type" :: Text)]
        (refusal, agentTypes) `shouldBe` (Just "invalid input", [])
    it "refuse the handshake of a connection, which is not a fact" $ do
        d <- desk
        refused d "write_facts" ["facts" .= [toJSON asProcessor]] `shouldReturn` Just "unprocessable"
  where
    -- taken as a fact, it would make the store send the gateway nothing more
    asProcessor = InitiatedConnection Connection{lastMessageTime = 0, uuids = mempty, role = Processor mempty}
    growers = AddedAgentType AgentType{what = HType.AgentType, uuid = UUID.nil, parent = Nothing}

-- | An engine in memory, with the operations of Bazalt.
data Desk = Desk
    { engine :: Engine State
    , book :: Registry State
    }

desk :: IO Desk
desk = Desk <$> inMemoryEngine (\_ s fact -> Right (apply fact s)) State.empty <*> either (fail . show) pure catalogue

run :: Desk -> Text -> [Pair] -> IO (Either Refusal Answer)
run d name fields = do
    operation <- maybe (fail ("There is no operation " <> T.unpack name)) pure (findOperation name d.book)
    asked <- newContext Nothing
    execute d.engine asked operation (object fields)

-- | Run a command that must be processed, and give the facts it wrote.
write :: Desk -> Text -> [Pair] -> IO [Payload]
write d name fields =
    run d name fields >>= \case
        Right (Outcomes written) | all ((== Processed) . snd) written -> pure (map fst written)
        Right (Outcomes written) -> fail (T.unpack name <> " was not processed: " <> show (map snd written))
        Right (Output _) -> fail (T.unpack name <> " is not a command")
        Left refusal -> fail (T.unpack name <> " was refused: " <> show refusal)

ask :: Desk -> Text -> [Pair] -> IO Value
ask d name fields =
    run d name fields >>= \case
        Right (Output answer) -> pure answer
        Right (Outcomes _) -> fail (T.unpack name <> " is not a query")
        Left refusal -> fail (T.unpack name <> " was refused: " <> show refusal)

-- | The kind of refusal a call met, if it met one.
refused :: Desk -> Text -> [Pair] -> IO (Maybe Text)
refused d name fields = either (Just . kind) (const Nothing) <$> run d name fields
  where
    kind = \case
        InvalidInput _ -> "invalid input"
        Unprocessable _ -> "unprocessable"
        NotFound _ -> "not found"

-- | What a value holds under a path of fields, or null.
at :: [Key] -> Value -> Value
at path value = foldl (\inner key -> fromMaybe Null (parseMaybe parseJSON inner >>= KM.lookup key)) value path

-- | The items of a list a value holds under a path.
rowsAt :: [Key] -> Value -> [Value]
rowsAt path = fromMaybe [] . parseMaybe parseJSON . at path
