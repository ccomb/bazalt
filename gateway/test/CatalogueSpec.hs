{-# LANGUAGE OverloadedStrings #-}

-- | The operations that read and write any fact, called as a client would, from an empty journal.
module CatalogueSpec (spec) where

import AgentType.AgentType (AgentType (..))
import Data.Aeson (object, toJSON, (.=))
import Data.Text (Text)
import Data.UUID qualified as UUID
import Desk
import Hierarchy.Type qualified as HType
import Payload (Connection (..), Payload (AddedAgentType, InitiatedConnection), Role (Processor))
import Test.Hspec

spec :: Spec
spec = describe "the operations on any fact" $ do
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
