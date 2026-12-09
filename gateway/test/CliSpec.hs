{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The command line reads the same registry as the two other ways in: it
lists what they serve, describes what they describe, and a call answers what
the HTTP route answers.
-}
module CliSpec (spec) where

import Control.Monad (forM_)
import Data.Aeson (Value, decode, encode, object, (.=))
import Data.ByteString.Lazy qualified as BL
import Data.Either (isLeft)
import Data.Text (Text)
import Data.Text qualified as T
import Gateway.Cli (Called (..), Result (..), calling, describing, listing)
import Gateway.Engine (Engine, inMemoryEngine)
import Gateway.Operation (Registry, callerNamed, nameText, operations)
import Test.Hspec
import Toy

served :: IO (Registry Toy)
served = either (fail . show) pure toyRegistry

-- | Call the toy registry from the command line, for no one in particular.
call :: Engine Toy -> Text -> Value -> IO Called
call engine operation input = served >>= \registry -> calling registry (pure engine) Nothing operation (BL.toStrict (encode input))

spec :: Spec
spec = do
    describe "the list of the operations" $
        it "has one line per operation of the registry, its name first, then its title" $ do
            registry <- served
            map (T.words . T.strip) (T.lines (listing registry)) `shouldSatisfy` (\rows -> map (take 1) rows == map ((: []) . nameText . fst) (operations registry))
            listing registry `shouldSatisfy` T.isInfixOf "count_notes       Count the notes"

    describe "the description of an operation" $ do
        it "gives what it is for and the schema of its input" $ do
            registry <- served
            describing registry "read_note" `shouldSatisfy` either (const False) (\card -> all (`T.isInfixOf` card) ["Read one note", "count_notes says how many there are", "\"position\""])
        it "says so when no operation has that name" $ do
            registry <- served
            describing registry "read_notes" `shouldSatisfy` isLeft

    describe "a call" $ do
        it "answers what the HTTP route answers, for every query" $
            -- a command draws its identifiers from its request: two calls never write the same message
            forM_ (filter ((/= "remove_resources") . fst) examples) $ \(operation, input) -> do
                (app, engine) <- toyGateway
                called <- call engine operation input
                route <- callApi app operation input
                (operation, called.result, Just called.answer) `shouldBe` (operation, Done, decode route.body)
        it "is done when the engine processed every message of a command" $ do
            engine <- inMemoryEngine write start
            (.result) <$> call engine "remove_resources" (object ["labels" .= ["shelf" :: Text]]) `shouldReturn` Done
        it "names the agent who asks" $ do
            engine <- inMemoryEngine write start
            registry <- served
            called <- calling registry (pure engine) (callerNamed "00000000-0000-0000-0000-000000000007") "who_asks" "{}"
            called.answer `shouldBe` object ["agent" .= ("00000000-0000-0000-0000-000000000007" :: Text)]
        it "is not done when the operation refuses" $ do
            engine <- inMemoryEngine write start
            registry <- served
            (.result) <$> calling registry (pure engine) Nothing "read_note" "{\"position\": 9}" `shouldReturn` NotDone
        it "is not done, and reaches no engine, when no operation has that name or when the input is not JSON" $ do
            registry <- served
            outcomes <- traverse (\(operation, input) -> (.result) <$> calling registry (fail "the engine was reached") Nothing operation input) [("read_notes", "{}"), ("read_note", "{position")]
            outcomes `shouldBe` [NotDone, NotDone]
        it "is not known to be done when the engine does not answer in time" $
            (.result) <$> call silent "remove_resources" (object ["labels" .= ["shelf" :: Text]]) `shouldReturn` NotKnown
