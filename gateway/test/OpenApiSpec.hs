{-# LANGUAGE OverloadedStrings #-}

{- | The OpenAPI document and the MCP tool list are two readings of the same
registry: they name the same operations and give them the same schemas.
-}
module OpenApiSpec (spec) where

import Control.Monad (forM_)
import Data.Aeson (Object, Value (..), object, parseJSON, (.=))
import Data.Aeson.Key (fromText, toText)
import Data.Aeson.KeyMap qualified as KM
import Data.Aeson.Types (parseMaybe)
import Data.List (sort)
import Data.Maybe (isJust)
import Data.Text (Text)
import Data.Text qualified as T
import Test.Hspec
import Toy

spec :: Spec
spec = describe "the OpenAPI document" $ do
    it "has one path for each operation, under the name of its tool" $ do
        app <- toyApp
        document <- send app (asking "GET" ["api", "v1", "openapi.json"] bearer) ""
        tools <- rpc app [] (legacy "tools/list" [])
        status document `shouldBe` 200
        fmap (map toText . KM.keys) (fieldAs ["paths"] document :: Maybe Object)
            `shouldSatisfy` maybe False (`sameAs` ["/api/v1/" <> operation | (operation, _) <- examples])
        fmap (map (at ["name"])) (listed tools) `shouldBe` Just [Just (String operation) | (operation, _) <- examples]

    it "says of each operation what its tool says: name, description and input schema" $ do
        app <- toyApp
        document <- send app (asking "GET" ["api", "v1", "openapi.json"] bearer) ""
        tools <- maybe (fail "tools/list gave no tools") pure . listed =<< rpc app [] (legacy "tools/list" [])
        forM_ tools $ \tool -> do
            operation <- maybe (fail "a tool has no name") pure (at ["name"] tool >>= parseMaybe parseJSON)
            let route keys = field (["paths", fromText ("/api/v1/" <> operation), "post"] <> keys) document
            route ["operationId"] `shouldBe` Just (String operation)
            route ["description"] `shouldBe` at ["description"] tool
            route ["summary"] `shouldBe` at ["annotations", "title"] tool
            route ["requestBody", "content", "application/json", "schema"] `shouldBe` at ["inputSchema"] tool
            route ["responses", "200", "content", "application/json", "schema", "type"] `shouldBe` Just "object"
            route ["responses", "default", "content", "application/json", "schema"] `shouldSatisfy` isJust

    it "describes every answer a command gives: each status, with the fields of its body" $ do
        app <- toyApp
        unanswered <- serving silent
        document <- send app (asking "GET" ["api", "v1", "openapi.json"] bearer) ""
        written <- callApi app "remove_resources" (removing ["shelf"])
        waiting <- callApi unanswered "remove_resources" (removing ["shelf"])
        refused <- callApi app "remove_resources" (removing ["crate", "crate"])
        misspelt <- callApi app "remove_resources" (object ["label" .= ("crate" :: Text)])
        let answer code keys = field (["paths", "/api/v1/remove_resources", "post", "responses", code, "content", "application/json", "schema"] <> keys) document
        map status [written, waiting, refused, misspelt] `shouldBe` [200, 202, 422, 400]
        -- What became of the messages has a status of its own each time, and its body is described there.
        forM_ [written, waiting, refused] $ \reply ->
            (status reply, fieldsOf reply) `shouldSatisfy` \(code, found) -> found `allIn` (answer (fromText (T.pack (show code))) ["properties"] >>= keysOf)
        fieldsOf refused `shouldBe` Just ["error", "outcomes"]
        -- Any other status is a refusal, which the default answer describes.
        answer "default" ["$ref"] `shouldBe` Just "#/components/schemas/Error"
        fieldsOf misspelt `shouldSatisfy` (`allIn` (field ["components", "schemas", "Error", "properties"] document >>= keysOf))
  where
    sameAs :: [Text] -> [Text] -> Bool
    sameAs found expected = sort found == sort expected
    removing :: [Text] -> Value
    removing labels = object ["labels" .= labels]
    keysOf :: Value -> Maybe [Text]
    keysOf = fmap (sort . map toText . KM.keys) . (parseMaybe parseJSON :: Value -> Maybe Object)
    fieldsOf :: Reply -> Maybe [Text]
    fieldsOf reply = json reply >>= keysOf
    -- Whether the fields found are all among those declared, both being known.
    allIn :: Maybe [Text] -> Maybe [Text] -> Bool
    allIn found declared = (all . flip elem <$> declared <*> found) == Just True
