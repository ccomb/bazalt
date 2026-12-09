{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

{- | A client reads a tool's schema on its own, and some refuse the whole
tool over one loose end: a reference to follow, an array that does not say
what it holds, an object that does not say it takes nothing else.
-}
module SchemaSpec (spec) where

import Control.Monad (forM_)
import Data.Aeson (Object, Value (..), parseJSON, toJSON)
import Data.Aeson.KeyMap qualified as KM
import Data.Aeson.Types (parseMaybe)
import Data.Foldable (toList)
import Data.Maybe (isJust, isNothing)
import Data.Text (Text)
import Gateway.Operation (operations, outputSchema)
import Test.Hspec
import Toy

-- | What is wrong in a schema, wherever it is nested.
faults :: Value -> [Text]
faults = \case
    Object fields -> here fields <> concatMap faults (KM.elems fields)
    Array items -> concatMap faults (toList items)
    String _ -> []
    Number _ -> []
    Bool _ -> []
    Null -> []
  where
    here :: Object -> [Text]
    here fields =
        ["an object that takes other fields" | KM.lookup "type" fields == Just "object", KM.lookup "additionalProperties" fields /= Just (Bool False)]
            <> ["an array that does not say what it holds" | KM.lookup "type" fields == Just "array", isNothing (KM.lookup "items" fields >>= parseMaybe parseJSON :: Maybe Object)]
            <> ["a reference" | KM.member "$ref" fields]

-- | The tools the endpoint lists.
listedTools :: IO [Value]
listedTools = do
    app <- toyApp
    maybe (fail "tools/list gave no tools") pure . listed =<< rpc app [] (legacy "tools/list" [])

spec :: Spec
spec = describe "the schema of a tool" $ do
    it "is there for every operation, as an object that names its properties" $ do
        tools <- listedTools
        length tools `shouldBe` length toyOperations
        forM_ tools $ \tool -> do
            at ["inputSchema", "type"] tool `shouldBe` Just "object"
            at ["inputSchema", "properties"] tool `shouldSatisfy` isJust

    it "closes every object, says what every array holds and keeps no reference" $ do
        tools <- listedTools
        forM_ tools $ \tool -> (at ["name"] tool, faults <$> at ["inputSchema"] tool) `shouldBe` (at ["name"] tool, Just [])

    it "does so inside a nested object and an array, and leaves an optional field out of what is required" $ do
        tools <- listedTools
        let search = [schema | tool <- tools, at ["name"] tool == Just "search_notes", Just schema <- [at ["inputSchema"] tool]]
        map (at ["properties", "within", "additionalProperties"]) search `shouldBe` [Just (Bool False)]
        map (at ["properties", "within", "properties", "up_to", "type"]) search `shouldBe` [Just "integer"]
        map (at ["properties", "terms", "items", "type"]) search `shouldBe` [Just "string"]
        map (at ["required"]) search `shouldBe` [Just (toJSON ["terms" :: Text, "within"])]

    it "holds for what an operation answers too" $ do
        served <- either (fail . show) pure toyRegistry
        forM_ (operations served) $ \(_, operation) -> faults (outputSchema operation) `shouldBe` []
