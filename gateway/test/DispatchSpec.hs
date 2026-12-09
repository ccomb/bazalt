{-# LANGUAGE OverloadedStrings #-}

{- | Every operation of the registry is served both as an MCP tool and as an
HTTP route, and both read its input the same way: what one refuses, the other
refuses, in a sentence that says what is wrong.
-}
module DispatchSpec (spec) where

import Control.Monad (forM_)
import Data.Aeson (Value (..), decodeStrict, object, (.=))
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding (encodeUtf8)
import Gateway.Operation (nameText, operations)
import Test.Hspec
import Toy

-- | The sentence of a refusal over HTTP.
message :: Reply -> Maybe Text
message = fieldAs ["error", "message"]

-- | Whether a sentence is there and holds these words.
says :: Text -> Maybe Text -> Bool
says = maybe False . T.isInfixOf

-- | A search whose input has one field more than the operation knows.
misspelt :: Value
misspelt = object ["terms" .= ["apples" :: Text], "limt" .= (1 :: Int), "within" .= object ["from" .= (1 :: Int)]]

-- | A search whose nested object has one field more than the operation knows.
misspeltInside :: Value
misspeltInside = object ["terms" .= ["apples" :: Text], "within" .= object ["from" .= (1 :: Int), "upto" .= (2 :: Int)]]

spec :: Spec
spec = do
    describe "every operation of the registry" $ do
        it "has an input the tests call it with" $
            fmap (map (nameText . fst) . operations) toyRegistry `shouldBe` Right (map fst examples)

        it "answers through tools/call" $ do
            app <- toyApp
            forM_ examples $ \(operation, input) -> do
                reply <- callTool app operation input
                (operation, field ["result", "isError"] reply) `shouldBe` (operation, Just (Bool False))

        it "answers through its HTTP route" $ do
            app <- toyApp
            forM_ examples $ \(operation, input) -> do
                reply <- callApi app operation input
                (operation, status reply) `shouldBe` (operation, 200)

        it "gives the same output both ways" $ do
            app <- toyApp
            forM_ (filter ((/= "remove_resources") . fst) examples) $ \(operation, input) -> do
                tool <- callTool app operation input
                route <- callApi app operation input
                (operation, toolText tool >>= decodeStrict . encodeUtf8) `shouldBe` (operation, json route)

        it "tells a query who asks, as it tells a command, and names no one when the proxy names no one" $ do
            app <- toyApp
            route <- send app (asking "POST" ["api", "v1", "who_asks"] (bearer <> [("X-Bazalt-Agent", "00000000-0000-0000-0000-000000000007")])) "{}"
            tool <- rpc app [("X-Bazalt-Agent", "00000000-0000-0000-0000-000000000007")] (legacy "tools/call" ["name" .= ("who_asks" :: Text), "arguments" .= object []])
            anonymous <- callApi app "who_asks" (object [])
            (field ["agent"] route, toolText tool, json anonymous) `shouldBe` (Just "00000000-0000-0000-0000-000000000007", Just "{\"agent\":\"00000000-0000-0000-0000-000000000007\"}", Just (object []))

        it "reads the state it is given" $ do
            app <- toyApp
            json <$> callApi app "count_notes" (object []) `shouldReturn` Just (object ["count" .= (3 :: Int)])
            json <$> callApi app "search_notes" (object ["terms" .= ["buy" :: Text], "limit" .= (1 :: Int), "within" .= object ["from" .= (2 :: Int)]])
                `shouldReturn` Just (object ["matches" .= ["buy red apples" :: Text]])

    describe "a name the registry does not have" $ do
        it "is refused by tools/call, as the tool's own answer" $ do
            app <- toyApp
            reply <- callTool app "burn_notes" (object [])
            field ["result", "isError"] reply `shouldBe` Just (Bool True)
            toolText reply `shouldSatisfy` says "burn_notes"

        it "is refused by HTTP with 404" $ do
            app <- toyApp
            reply <- callApi app "burn_notes" (object [])
            (status reply, field ["error", "code"] reply) `shouldBe` (404, Just "not_found")
            message reply `shouldSatisfy` says "burn_notes"

    describe "a misspelt field" $ do
        it "is refused by tools/call in a sentence that names it" $ do
            app <- toyApp
            reply <- callTool app "search_notes" misspelt
            field ["result", "isError"] reply `shouldBe` Just (Bool True)
            toolText reply `shouldSatisfy` says "The field \"limt\" is not one this operation knows. The fields there are: limit, terms, within."

        it "is refused by HTTP with 400, in a sentence that names it" $ do
            app <- toyApp
            reply <- callApi app "search_notes" misspelt
            (status reply, field ["error", "code"] reply) `shouldBe` (400, Just "invalid_input")
            message reply `shouldSatisfy` says "limt"

        it "is refused inside a nested object too" $ do
            app <- toyApp
            tool <- callTool app "search_notes" misspeltInside
            route <- callApi app "search_notes" misspeltInside
            toolText tool `shouldSatisfy` says "upto"
            (status route, says "upto" (message route)) `shouldBe` (400, True)

        it "is refused where the operation takes no field at all" $ do
            app <- toyApp
            reply <- callApi app "count_notes" (object ["verbose" .= True])
            (status reply, says "verbose" (message reply)) `shouldBe` (400, True)

    describe "an input the operation cannot take" $ do
        it "is refused with 400 when a required field is missing, at any depth, in a sentence that names it" $ do
            app <- toyApp
            outer <- callApi app "read_note" (object [])
            inner <- callApi app "search_notes" (object ["terms" .= ([] :: [Text]), "within" .= object []])
            (status outer, message outer) `shouldSatisfy` \(code, sentence) -> code == 400 && says "The field \"position\" is required and is missing." sentence
            (status inner, message inner) `shouldSatisfy` \(code, sentence) -> code == 400 && says "The field \"from\" is required and is missing." sentence

        it "is refused with 400 when a field has the wrong type, saying which" $ do
            app <- toyApp
            reply <- callApi app "read_note" (object ["position" .= ("two" :: Text)])
            (status reply, field ["error", "code"] reply) `shouldBe` (400, Just "invalid_input")
            message reply `shouldSatisfy` says "position"

        it "is refused with 400 when the body is not JSON" $ do
            app <- toyApp
            reply <- send app (asking "POST" ["api", "v1", "count_notes"] bearer) "{"
            (status reply, field ["error", "code"] reply) `shouldBe` (400, Just "invalid_input")

        it "is refused with 404 when it names something that does not exist" $ do
            app <- toyApp
            route <- callApi app "read_note" (object ["position" .= (9 :: Int)])
            tool <- callTool app "read_note" (object ["position" .= (9 :: Int)])
            (status route, field ["error", "code"] route) `shouldBe` (404, Just "not_found")
            (field ["result", "isError"] tool, says "position 9" (toolText tool)) `shouldBe` (Just (Bool True), True)

        it "is refused with 422 when the engine will not do it" $ do
            app <- toyApp
            route <- callApi app "search_notes" (object ["terms" .= ([] :: [Text]), "within" .= object ["from" .= (0 :: Int)]])
            (status route, field ["error", "code"] route) `shouldBe` (422, Just "refused")

    describe "an address that is no operation" $
        it "is refused with 404, saying how operations are called" $ do
            app <- toyApp
            reply <- send app (asking "GET" ["api", "v1", "count_notes"] bearer) ""
            (status reply, says "POST /api/v1/" (message reply)) `shouldBe` (404, True)
