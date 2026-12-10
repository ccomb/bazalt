{-# LANGUAGE OverloadedStrings #-}

-- | The operations that read and write any fact, called as a client would, from an empty journal.
module CatalogueSpec (spec) where

import AgentType.AgentType (AgentType (..))
import Configuration (Configuration (ZoneDisplay))
import Configuration.Zone (Zone (SmallcardZone))
import Configuration.Zone.Fragment qualified as Zone
import Data.Aeson (object, toJSON, (.=))
import Data.Text (Text)
import Data.UUID qualified as UUID
import Desk
import Hierarchy.Type qualified as HType
import Ident.Fragment qualified as Ident
import Ident.IdentifierType (IdentifierType (..))
import Payload (Connection (..), Payload (AddedAgentType, AddedIdentifierType, Configured, InitiatedConnection), Role (Processor))
import Scope (Scope (Anything, HasType))
import Test.Hspec
import Type (Type (TType))
import Typed.Type qualified as TType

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
    it "take back only an item that is there, of the kind that is said" $ do
        d <- desk
        _ <- write d "write_facts" ["facts" .= [toJSON growers]]
        asEvent <- refused d "remove_item" ["kind" .= ("event" :: Text), "id" .= UUID.nil]
        asItself <- refused d "remove_item" ["kind" .= ("agent_type" :: Text), "id" .= UUID.nil]
        (asEvent, asItself) `shouldBe` (Just "not found", Nothing)

    it "name an item by the identifier its kind already shows, and leave that display as it is" $ do
        d <- desk
        _ <- write d "write_facts" ["facts" .= map toJSON [growers, AddedIdentifierType (IdentifierType "Nom" [Ident.Free ""] ofAgents True True), Configured (ZoneDisplay SmallcardZone [Zone.IdentifierName "Nom"] ofAgents)]]
        written <- write d "add_item" ["kind" .= ("agent" :: Text), "name" .= ("Ada" :: Text), "type" .= UUID.nil]
        listed <- rowsAt ["items"] <$> ask d "list_items" ["kind" .= ("agent" :: Text)]
        (map (at ["what"] . toJSON) written, map (at ["name"]) listed) `shouldBe` (["AddedAgent", "AddedIdentifier"], ["Ada"])

    it "name an item by the identifier everything shows, when a studio configured it for anything" $ do
        d <- desk
        _ <- write d "write_facts" ["facts" .= map toJSON [growers, AddedIdentifierType (IdentifierType "Label" [Ident.Free ""] Anything True True), Configured (ZoneDisplay SmallcardZone [Zone.IdentifierName "Label"] Anything)]]
        written <- write d "add_item" ["kind" .= ("agent" :: Text), "name" .= ("Ada" :: Text), "type" .= UUID.nil]
        listed <- rowsAt ["items"] <$> ask d "list_items" ["kind" .= ("agent" :: Text)]
        (map (at ["what"] . toJSON) written, map (at ["name"]) listed) `shouldBe` (["AddedAgent", "AddedIdentifier"], ["Ada"])

    it "refuse the handshake of a connection, which is not a fact" $ do
        d <- desk
        refused d "write_facts" ["facts" .= [toJSON asProcessor]] `shouldReturn` Just "unprocessable"
  where
    -- taken as a fact, it would make the store send the gateway nothing more
    asProcessor = InitiatedConnection Connection{lastMessageTime = 0, uuids = mempty, role = Processor mempty}
    growers = AddedAgentType AgentType{what = HType.AgentType, uuid = UUID.nil, parent = Nothing}
    ofAgents = HasType (TType TType.Agent)
