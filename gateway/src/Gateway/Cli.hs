{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The command line: every operation of the registry, called from a
terminal or a script. The registry alone gives the list of the operations and
what each takes, and a call answers what the HTTP API answers.
-}
module Gateway.Cli (
    Called (..),
    Result (..),
    listing,
    describing,
    calling,
) where

import Data.Aeson (Value, eitherDecodeStrict, encode)
import Data.ByteString (ByteString)
import Data.ByteString.Lazy qualified as BL
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding (decodeUtf8Lenient)
import Gateway.Engine (Engine, execute, newContext)
import Gateway.Http (replied)
import Gateway.Operation (About (..), Caller, Refusal (..), Registry, about, findOperation, inputSchema, nameText, operations)
import Network.HTTP.Types (status200, status202)

-- | Whether a call did what was asked: what a script tests, where a person reads the answer.
data Result
    = Done
    | -- | Taken, and no answer came in time: it may still be done.
      NotKnown
    | NotDone
    deriving (Eq, Show)

data Called = Called
    { result :: Result
    , answer :: Value
    -- ^ The body the HTTP API would answer.
    }

-- | Every operation, one per line: its name, then what it is for.
listing :: Registry s -> Text
listing registry = T.unlines [T.justifyLeft width ' ' name <> "  " <> (about operation).title | (name, operation) <- named]
  where
    named = [(nameText name, operation) | (name, operation) <- operations registry]
    width = foldr (max . T.length . fst) 0 named

-- | What an operation is for and the input it takes, or that there is none of that name.
describing :: Registry s -> Text -> Either Text Text
describing registry called = maybe (Left (unknown called)) (Right . card) (findOperation called registry)
  where
    card operation =
        let told = about operation
         in T.unlines [told.title, "", told.description, "", "Its input, as a JSON Schema:", decodeUtf8Lenient (BL.toStrict (encode (inputSchema operation)))]

{- | Call an operation by its name, on an input given as JSON text, for the
agent who asks when one is named. The engine is reached only for a name the
registry has and an input that is JSON: a slip of the hand is told at once,
with no journal to read first.
-}
calling :: Registry s -> IO (Engine s) -> Maybe Caller -> Text -> ByteString -> IO Called
calling registry reach caller called input = said <$> either (pure . Left) run asked
  where
    asked = (,) <$> maybe (Left (NotFound (unknown called))) Right (findOperation called registry) <*> either (Left . notJson) Right (eitherDecodeStrict input)
    run (operation, value) = do
        engine <- reach
        context <- newContext caller
        execute engine context operation value
    notJson err = InvalidInput ("The input is not JSON: " <> T.pack err <> ". Give it as a JSON object, {} when the operation takes none.")
    said answered =
        let (status, body) = replied answered
         in Called{result = if status == status200 then Done else if status == status202 then NotKnown else NotDone, answer = body}

unknown :: Text -> Text
unknown called = "There is no operation named " <> called <> ". The subcommand list gives the operations."
