{-# LANGUAGE OverloadedStrings #-}

{- | A command decides which messages to write and the engine writes them:
the gateway hands them over with the context of the request, and answers
what became of each.
-}
module CommandSpec (spec) where

import Data.Aeson (Value (..), encode, object, toJSON, (.=))
import Data.Text (Text)
import Data.Text qualified as T
import Data.UUID qualified as UUID
import Gateway.Engine (Engine (..), execute, inMemoryEngine, newContext)
import Gateway.Operation (About (..), Context (..), NoInput (..), Operation, callerId, command, derivedUuid, sentence)
import Payload (Payload (..))
import ResourceType.Equivalence (Equivalence (Equivalence))
import Test.Hspec
import Toy

removing :: [Text] -> Value
removing labels = object ["labels" .= labels]

-- | The outcome of each message a reply over HTTP tells of, in order.
outcomes :: Reply -> Maybe [Maybe Value]
outcomes reply = map (at ["outcome"]) <$> (fieldAs ["outcomes"] reply :: Maybe [Value])

{- | A command whose second fact the ontology refuses: an equivalence
between a resource type and itself.
-}
equateWithItself :: Operation Toy
equateWithItself =
    command
        About{name = "equate_with_itself", title = "Equate a resource type with itself", description = "Remove a resource, then say a resource type is worth itself."}
        (\asked _ NoInput -> Right [RemovedResource (derivedUuid asked "shelf"), DefinedEquivalence (Equivalence UUID.nil UUID.nil 1 0)])

spec :: Spec
spec = describe "a command" $ do
    it "is refused whole, with the reason, when the ontology refuses one of its facts" $ do
        engine <- inMemoryEngine write start
        asked <- newContext Nothing
        refusal <- either (Just . sentence) (const Nothing) <$> execute engine asked equateWithItself (object [])
        written <- journal <$> readState engine
        refusal `shouldSatisfy` maybe False ("The ontology refuses a fact this request would write." `T.isPrefixOf`)
        length written `shouldBe` 0

    it "is refused whole, with the reason, when the engine would refuse one of its messages: those before it are not written" $ do
        engine <- (\free -> free{accepts = write}) <$> inMemoryEngine write start
        asked <- newContext Nothing
        refusal <- either (Just . sentence) (const Nothing) <$> execute engine asked removeResources (removing ["shelf", "shelf"])
        written <- journal <$> readState engine
        (T.isPrefixOf "This message was already written." <$> refusal, length written) `shouldBe` (Just True, 0)

    it "hands its messages to the engine, in order, with who asked and one request for all" $ do
        (app, engine) <- toyGateway
        reply <- send app (asking "POST" ["api", "v1", "remove_resources"] (bearer <> [("X-Bazalt-Agent", "00000000-0000-0000-0000-000000000007")])) (encode (removing ["shelf", "crate"]))
        written <- journal <$> readState engine
        status reply `shouldBe` 200
        map (fmap (UUID.toText . callerId) . caller . fst) written `shouldBe` [Just "00000000-0000-0000-0000-000000000007", Just "00000000-0000-0000-0000-000000000007"]
        map (request . fst) written `shouldBe` map (request . fst) (take 1 written <> take 1 written)
        map snd written `shouldBe` [RemovedResource (derivedUuid asked label) | ((asked, _), label) <- zip written ["shelf", "crate"]]

    it "names no one when the proxy names no one, and refuses a name that is not the identifier of an agent" $ do
        (app, engine) <- toyGateway
        anonymous <- callApi app "remove_resources" (removing ["shelf"])
        blank <- send app (asking "POST" ["api", "v1", "remove_resources"] (bearer <> [("X-Bazalt-Agent", "agent-7")])) (encode (removing ["crate"]))
        written <- journal <$> readState engine
        (status anonymous, status blank) `shouldBe` (200, 400)
        map (caller . fst) written `shouldBe` [Nothing]

    it "answers each message with its outcome" $ do
        (app, engine) <- toyGateway
        reply <- callApi app "remove_resources" (removing ["shelf", "crate"])
        written <- journal <$> readState engine
        outcomes reply `shouldBe` Just [Just "processed", Just "processed"]
        (map (at ["payload"]) <$> fieldAs ["outcomes"] reply) `shouldBe` Just (map (Just . toJSON . snd) written)

    it "answers 422 over HTTP when the engine refuses a message, saying which and why" $ do
        (app, engine) <- toyGateway
        reply <- callApi app "remove_resources" (removing ["shelf", "shelf"])
        written <- journal <$> readState engine
        (status reply, field ["error", "code"] reply) `shouldBe` (422, Just "refused")
        outcomes reply `shouldBe` Just [Just "processed", Just "refused"]
        (map (at ["reason"]) <$> (fieldAs ["outcomes"] reply :: Maybe [Value])) `shouldBe` Just [Nothing, Just "This message was already written."]
        length written `shouldBe` 1

    it "answers isError over MCP when the engine refuses a message, saying which and why" $ do
        app <- toyApp
        reply <- callTool app "remove_resources" (removing ["shelf", "shelf"])
        field ["result", "isError"] reply `shouldBe` Just (Bool True)
        toolText reply `shouldSatisfy` maybe False (T.isInfixOf "This message was already written.")
        toolText reply `shouldSatisfy` maybe False (T.isInfixOf "\"outcome\":\"processed\"")

    it "answers a tool's success over MCP when every message was written" $ do
        app <- toyApp
        reply <- callTool app "remove_resources" (removing ["shelf", "crate"])
        field ["result", "isError"] reply `shouldBe` Just (Bool False)
        toolText reply `shouldSatisfy` maybe False (T.isInfixOf "\"outcome\":\"processed\"")

    it "answers 202 over HTTP, and no error over MCP, when the engine has not answered in time" $ do
        app <- serving silent
        route <- callApi app "remove_resources" (removing ["shelf"])
        tool <- callTool app "remove_resources" (removing ["shelf"])
        (status route, outcomes route) `shouldBe` (202, Just [Just "pending"])
        field ["result", "isError"] tool `shouldBe` Just (Bool False)
