{-# LANGUAGE OverloadedStrings #-}

module AskSpec (spec) where

import Data.Aeson (object, (.=))
import Data.Maybe (fromMaybe)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Tables.Ask
import Test.Hspec

importer, table :: UUID
importer = fromMaybe UUID.nil (UUID.fromText "00000000-0000-4000-8000-000000000001")
table = fromMaybe UUID.nil (UUID.fromText "00000000-0000-4000-8000-000000000002")

spec :: Spec
spec = describe "what a browser may ask" $ do
    it "lists the tables" $ do
        asked "GET" ["api", "tables"] `shouldBe` Right (Reading ListTables)
        operation importer ListTables `shouldBe` ("list_tables", object [])
    it "reads a table for the agent the service was started for, whatever the browser says" $ do
        asked "GET" ["api", "tables", UUID.toText table] `shouldBe` Right (Reading (ReadTable table))
        operation importer (ReadTable table) `shouldBe` ("read_table", object ["table" .= table, "agent" .= importer])
    it "refuses what is not the identifier of a table" $
        asked "GET" ["api", "tables", "add_table"] `shouldBe` Left (NotAnIdentifier "add_table")
    it "passes no other operation on to the gateway" $ do
        asked "GET" ["api", "v1", "write_facts"] `shouldBe` Left NoSuchAddress
        asked "POST" ["api", "tables"] `shouldBe` Left NoSuchAddress
    it "serves its page and the program of the page, and no other file" $ do
        asked "GET" [] `shouldBe` Right Page
        asked "GET" ["static", "app.js"] `shouldBe` Right Script
        asked "GET" ["static", "index.html"] `shouldBe` Left NoSuchAddress
        asked "GET" ["static", "../index.html"] `shouldBe` Left NoSuchAddress
