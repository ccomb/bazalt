{-# LANGUAGE OverloadedStrings #-}

module AskSpec (spec) where

import Data.Aeson (object, (.=))
import Data.Foldable (for_)
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import Data.Time.Calendar (fromGregorian)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Network.HTTP.Types (Method, QueryText)
import Tables.Ask
import Test.Hspec

importer, table, accountant :: UUID
importer = fromMaybe UUID.nil (UUID.fromText "00000000-0000-4000-8000-000000000001")
table = fromMaybe UUID.nil (UUID.fromText "00000000-0000-4000-8000-000000000002")
accountant = fromMaybe UUID.nil (UUID.fromText "00000000-0000-4000-8000-000000000003")

-- | A request with nothing after its address, for which the proxy names no one.
asked_ :: Method -> [Text] -> Either Refused Asked
asked_ method path = asked method path [] []

-- | A request that names no one, with what follows its address.
query :: Method -> [Text] -> QueryText -> Either Refused Asked
query method path given = asked method path given []

spec :: Spec
spec = describe "what a browser may ask" $ do
    it "lists the tables" $ do
        asked_ "GET" ["api", "tables"] `shouldBe` Right (Reading ListTables)
        operation importer ListTables `shouldBe` ("list_tables", object [])
    it "reads a table for the agent the service was started for, whatever the browser says" $ do
        asked_ "GET" ["api", "tables", UUID.toText table] `shouldBe` Right (Reading (ReadTable table Nothing Nothing))
        operation importer (ReadTable table Nothing Nothing) `shouldBe` ("read_table", object ["table" .= table, "agent" .= importer])
    it "reads a table a row opened with the contract of that row" $ do
        query "GET" ["api", "tables", UUID.toText table] [("with", Just (UUID.toText importer)), ("agent", Just "another")] `shouldBe` Right (Reading (ReadTable table (Just importer) Nothing))
        operation importer (ReadTable table (Just table) Nothing) `shouldBe` ("read_table", object ["table" .= table, "agent" .= importer, "with" .= table])
        query "GET" ["api", "tables", UUID.toText table] [("with", Just "write_facts")] `shouldBe` Left (NotAnIdentifier "write_facts")
    it "reads a table as of the day the browser gives, and refuses what is not a day" $ do
        let may31 = fromGregorian 2026 5 31
        query "GET" ["api", "tables", UUID.toText table] [("as_of", Just "2026-05-31")] `shouldBe` Right (Reading (ReadTable table Nothing (Just may31)))
        query "GET" ["api", "tables", UUID.toText table] [("with", Just (UUID.toText importer)), ("as_of", Just "2026-05-31")] `shouldBe` Right (Reading (ReadTable table (Just importer) (Just may31)))
        operation importer (ReadTable table (Just table) (Just may31)) `shouldBe` ("read_table", object ["table" .= table, "agent" .= importer, "with" .= table, "as_of" .= ("2026-05-31" :: Text)])
        query "GET" ["api", "tables", UUID.toText table] [("as_of", Just "yesterday")] `shouldBe` Left (NotADay "yesterday")
        query "GET" ["api", "tables", UUID.toText table] [("as_of", Just "")] `shouldBe` Left (NotADay "")
        query "GET" ["api", "tables", UUID.toText table] [("as_of", Just "2026-02-30")] `shouldBe` Left (NotADay "2026-02-30")
    it "lists what is to be checked for the agent the service was started for" $ do
        query "GET" ["api", "to-check"] [("agent", Just "another"), ("to_check", Just "false")] `shouldBe` Right (Reading ListToCheck)
        operation importer ListToCheck `shouldBe` ("list_statuses", object ["to_check" .= True, "agent" .= importer])
    it "answers an item for the person the proxy names, and passes on the status it gives with that name" $ do
        let answer said = ["api", "to-check", UUID.toText table, said]
            named = ("X-Bazalt-Agent", UUID.toASCIIBytes accountant)
            person = Person{agent = accountant, status = Nothing}
            assistant = Person{agent = accountant, status = Just "auto"}
        asked "PUT" (answer "yes") [] [named] `shouldBe` Right (Answering person Yes table)
        asked "PUT" (answer "no") [("agent", Just (UUID.toText importer))] [named] `shouldBe` Right (Answering person No table)
        asked "PUT" (answer "no") [] [named, ("X-Bazalt-Status", "auto")] `shouldBe` Right (Answering assistant No table)
        answering Yes table `shouldBe` ("validate_item", object ["id" .= table])
        answering No table `shouldBe` ("cancel_item", object ["id" .= table])
        speaking person `shouldBe` [named]
        speaking assistant `shouldBe` [named, ("X-Bazalt-Status", "auto")]
    it "answers nothing for a request that names no one, whatever status it carries" $
        for_ [[], [("X-Bazalt-Status", "auto")], [("X-Bazalt-Agent", "")], [("X-Bazalt-Agent", "the accountant")]] $ \headers ->
            asked "PUT" ["api", "to-check", UUID.toText table, "yes"] [] headers `shouldBe` Left NamesNoOne
    it "takes an answer by PUT only, which a browser never sends for the page of another site without asking first" $
        for_ ["GET", "POST"] $ \method ->
            asked method ["api", "to-check", UUID.toText table, "yes"] [] [("X-Bazalt-Agent", UUID.toASCIIBytes accountant)] `shouldBe` Left NoSuchAddress
    it "tells the page whether its reader may answer: a person who is named, not an assistant" $ do
        let may = asked "GET" ["api", "me"] []
        may [("X-Bazalt-Agent", UUID.toASCIIBytes accountant)] `shouldBe` Right (MayAnswer True)
        may [("X-Bazalt-Agent", UUID.toASCIIBytes accountant), ("X-Bazalt-Status", "proposed")] `shouldBe` Right (MayAnswer False)
        may [] `shouldBe` Right (MayAnswer False)
    it "refuses what is not the identifier of a table" $
        asked_ "GET" ["api", "tables", "add_table"] `shouldBe` Left (NotAnIdentifier "add_table")
    it "passes no other operation on to the gateway" $ do
        asked_ "GET" ["api", "v1", "write_facts"] `shouldBe` Left NoSuchAddress
        asked_ "POST" ["api", "tables"] `shouldBe` Left NoSuchAddress
        asked "PUT" ["api", "to-check", UUID.toText table, "remove_item"] [] [("X-Bazalt-Agent", UUID.toASCIIBytes accountant)] `shouldBe` Left NoSuchAddress
    it "serves its page, the program and the stylesheet of the page, and no other file" $ do
        asked_ "GET" [] `shouldBe` Right Page
        asked_ "GET" ["static", "app.js"] `shouldBe` Right Script
        asked_ "GET" ["static", "style.css"] `shouldBe` Right Style
        asked_ "GET" ["static", "index.html"] `shouldBe` Left NoSuchAddress
        asked_ "GET" ["static", "../index.html"] `shouldBe` Left NoSuchAddress
