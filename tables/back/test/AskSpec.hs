{-# LANGUAGE OverloadedStrings #-}

module AskSpec (spec) where

import Data.Aeson (object, (.=))
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Network.HTTP.Types (Method)
import Tables.Ask
import Test.Hspec

importer, table :: UUID
importer = fromMaybe UUID.nil (UUID.fromText "00000000-0000-4000-8000-000000000001")
table = fromMaybe UUID.nil (UUID.fromText "00000000-0000-4000-8000-000000000002")

-- | A request with nothing after its address.
asked_ :: Method -> [Text] -> Either Refused Asked
asked_ method path = asked method path []

spec :: Spec
spec = describe "what a browser may ask" $ do
    it "lists the tables" $ do
        asked_ "GET" ["api", "tables"] `shouldBe` Right (Reading ListTables)
        operation importer ListTables `shouldBe` ("list_tables", object [])
    it "reads a table for the agent the service was started for, whatever the browser says" $ do
        asked_ "GET" ["api", "tables", UUID.toText table] `shouldBe` Right (Reading (ReadTable table Nothing))
        operation importer (ReadTable table Nothing) `shouldBe` ("read_table", object ["table" .= table, "agent" .= importer])
    it "reads a table a row opened with the contract of that row" $ do
        asked "GET" ["api", "tables", UUID.toText table] [("with", Just (UUID.toText importer)), ("agent", Just "another")] `shouldBe` Right (Reading (ReadTable table (Just importer)))
        operation importer (ReadTable table (Just table)) `shouldBe` ("read_table", object ["table" .= table, "agent" .= importer, "with" .= table])
        asked "GET" ["api", "tables", UUID.toText table] [("with", Just "write_facts")] `shouldBe` Left (NotAnIdentifier "write_facts")
    it "refuses what is not the identifier of a table" $
        asked_ "GET" ["api", "tables", "add_table"] `shouldBe` Left (NotAnIdentifier "add_table")
    it "passes no other operation on to the gateway" $ do
        asked_ "GET" ["api", "v1", "write_facts"] `shouldBe` Left NoSuchAddress
        asked_ "POST" ["api", "tables"] `shouldBe` Left NoSuchAddress
    it "serves its page and the program of the page, and no other file" $ do
        asked_ "GET" [] `shouldBe` Right Page
        asked_ "GET" ["static", "app.js"] `shouldBe` Right Script
        asked_ "GET" ["static", "index.html"] `shouldBe` Left NoSuchAddress
        asked_ "GET" ["static", "../index.html"] `shouldBe` Left NoSuchAddress
