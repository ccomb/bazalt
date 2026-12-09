{-# LANGUAGE DeriveAnyClass #-}
{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE OverloadedStrings #-}

{- | A registry holds only operations a client can call: each under a name of
its own that every client accepts, with schemas a client can read.
-}
module RegistrySpec (spec) where

import Data.Aeson (FromJSON, object, (.=))
import Data.Map (Map)
import Data.Maybe (mapMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Data.UUID qualified as UUID
import Data.Word (Word32)
import GHC.Generics (Generic)
import Gateway.Operation (About (..), Closed (..), Context (..), NoInput (..), Operation, Registry, RegistryError (..), RequestId (..), Run (..), ToSchema, derivedUuid, nameText, operationName, operations, query, registry, run, sentence)
import Test.Hspec
import Toy

-- | Why a list of operations is not served, if it is not.
refused :: Either RegistryError (Registry Toy) -> Maybe RegistryError
refused = either Just (const Nothing)

-- | An operation that is sound but for the name it is given.
named :: Text -> Operation Toy
named called = query About{name = called, title = "Count", description = "Count."} (\_ toy NoInput -> Right (Count (length (notes toy))))

-- | A type that contains itself.
data Folder = Folder
    { label :: Text
    , inside :: [Folder]
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Folder

-- | A record that holds a map: the names of its own fields are known, those inside the map are not.
newtype Stock = Stock {amounts :: Map Text Int}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Stock

-- | The context of a request whose identifier ends with this number.
requestOf :: Word32 -> Context
requestOf root = Context{caller = Nothing, request = RequestId (UUID.fromWords 0 0 0 root), arrivedAt = 0}

-- | A record that reads its JSON as records do by default, letting through any field it does not have.
newtype Loose = Loose {rank :: Int}
    deriving stock (Generic)
    deriving anyclass (FromJSON, ToSchema)

spec :: Spec
spec = do
    describe "an operation whose input type reads its JSON loosely" $
        it "still refuses a field the type does not have, because its schema does not name it" $
            case run (query About{name = "rank", title = "Rank", description = "Rank."} (\_ _ (Loose ranked) -> Right (Count ranked)) :: Operation Toy) of
                Command _ -> expectationFailure "a query was built as a command"
                Query answer -> do
                    answer (requestOf 1) start (object ["rank" .= (1 :: Int)]) `shouldBe` Right (object ["count" .= (1 :: Int)])
                    answer (requestOf 1) start (object ["rank" .= (1 :: Int), "rnak" .= (2 :: Int)]) `shouldSatisfy` either (T.isInfixOf "\"rnak\"" . sentence) (const False)

    describe "the name of an operation" $ do
        it "is lowercase words and digits joined by underscores" $
            map (fmap nameText . operationName) ["count_notes", "v2", "read_note_2"]
                `shouldBe` [Just "count_notes", Just "v2", Just "read_note_2"]

        it "is nothing else" $
            map nameText (mapMaybe operationName ["CountNotes", "countNotes", "count-notes", "count notes", "_count", "count_", "count__notes", "9lives", "", T.replicate 65 "a"])
                `shouldBe` []

    describe "a registry" $ do
        it "serves its operations in the order they were given" $
            fmap (map (nameText . fst) . operations) toyRegistry
                `shouldBe` Right ["count_notes", "read_note", "search_notes", "who_asks", "remove_resources"]

        it "refuses two operations of the same name" $
            refused (registry [countNotes, readNote, countNotes]) `shouldBe` (DuplicateName <$> operationName "count_notes")

        it "refuses a name that is not in snake_case" $
            refused (registry [countNotes, named "Count Notes"]) `shouldBe` Just (InvalidName "Count Notes")

        it "refuses an input that is not a record, which no client could fill by field" $
            refused (registry [query About{name = "echo", title = "Echo", description = "Echo."} (\_ _ (terms :: [Text]) -> Right terms) :: Operation Toy])
                `shouldBe` (InputNotAnObject <$> operationName "echo")

        it "refuses an input that is a map, whose fields have no name a schema could tell" $
            refused (registry [query About{name = "tally", title = "Tally", description = "Tally."} (\_ _ (counted :: Map Text Int) -> Right (Count (sum counted))) :: Operation Toy])
                `shouldBe` (InputNotAnObject <$> operationName "tally")

        it "serves a record that holds a map, and takes any key in that map" $
            case run tally of
                Command _ -> expectationFailure "a query was built as a command"
                Query answer -> do
                    refused (registry [tally]) `shouldBe` Nothing
                    answer (requestOf 1) start (object ["amounts" .= object ["apples" .= (2 :: Int), "pears" .= (3 :: Int)]]) `shouldBe` Right (object ["count" .= (5 :: Int)])

        it "refuses a type that contains itself, whose schema cannot be written in one piece" $
            refused (registry [query About{name = "open_folder", title = "Open", description = "Open."} (\_ _ folder -> Right (label (folder :: Folder))) :: Operation Toy])
                `shouldBe` (RecursiveSchema <$> operationName "open_folder")

    describe "an identifier derived from a request" $ do
        it "is the same for the same request and label" $
            derivedUuid (requestOf 1) "shelf" `shouldBe` derivedUuid (requestOf 1) "shelf"

        it "differs with the label and with the request" $ do
            derivedUuid (requestOf 1) "shelf" `shouldNotBe` derivedUuid (requestOf 1) "crate"
            derivedUuid (requestOf 1) "shelf" `shouldNotBe` derivedUuid (requestOf 2) "shelf"

        it "is a version 5 identifier" $
            T.take 1 (T.drop 14 (UUID.toText (derivedUuid (requestOf 1) "shelf"))) `shouldBe` "5"
  where
    tally :: Operation Toy
    tally = query About{name = "tally", title = "Tally", description = "Tally."} (\_ _ Stock{amounts} -> Right (Count (sum amounts)))
