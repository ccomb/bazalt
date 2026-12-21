{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

-- | What the tests of the cases share: an engine in memory with the operations of Bazalt, and short ways to call them.
module Desk (
    Desk,
    desk,
    by,
    write,
    news,
    new,
    ask,
    refused,
    at,
    rowsAt,
    tableNamed,
    headed,
    (=:),
    n,
    fires,
    addDays,
    nextDayOfMonth,
    endOfMonth,
    the,
    named,
    promise,
) where

import Data.Aeson (Value (..), object, toJSON, (.=))
import Data.Aeson.Key (Key)
import Data.Aeson.KeyMap qualified as KM
import Data.Aeson.Types (Pair, parseJSON, parseMaybe)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe, mapMaybe)
import Data.Scientific (Scientific)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Traversable (mapAccumL)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Gateway.Catalogue (catalogue, ruled)
import Gateway.Engine (Answer (..), Engine (..), execute, inMemoryEngine, newContext)
import Gateway.Operation (Caller, Outcome (..), Refusal (..), Registry, callerNamed, entering, findOperation)
import Ident.Identifier qualified as Identifier
import Ident.Numbering (given, number)
import Payload (Payload (AddedIdentifier))
import Rea.State (State (..))
import Rea.State qualified as State
import Status (Born)

-- | An engine in memory, with the operations of Bazalt.
data Desk = Desk
    { engine :: Engine State
    , book :: Registry State
    , caller :: Maybe Caller
    -- ^ who asks, when the proxy names an agent
    }

-- | The same desk, asked by that agent, whose entries are entered at that status when one is given.
by :: UUID -> Maybe Born -> Desk -> Desk
by agent status d = d{caller = maybe id entering status <$> callerNamed (UUID.toText agent)}

desk :: IO Desk
desk = (\engine book -> Desk{engine = engine{accepts = ruled}, book = book, caller = Nothing}) <$> inMemoryEngine (\context s -> ruled context s . numbered s) State.empty <*> either (fail . show) pure catalogue

{- | What the capability that numbers answers to a fact: an identifier gets
the next number of each of its sequences, by the rule that capability applies.
-}
numbered :: State -> Payload -> Payload
numbered s = \case
    AddedIdentifier i -> AddedIdentifier i{Identifier.fragments = snd (mapAccumL number last_ i.fragments)}
    other -> other
  where
    -- the state keeps no order of arrival: the last number of a sequence is the greatest it gave
    last_ = Map.unionsWith max (map (given Map.empty) (concatMap (.fragments) (Map.elems s.identifiers)))

run :: Desk -> Text -> [Pair] -> IO (Either Refusal Answer)
run d name fields = do
    operation <- maybe (fail ("There is no operation " <> T.unpack name)) pure (findOperation name d.book)
    asked <- newContext d.caller
    execute d.engine asked operation (object fields)

-- | Run a command that must be processed, and give the facts it wrote.
write :: Desk -> Text -> [Pair] -> IO [Payload]
write d name fields =
    run d name fields >>= \case
        Right (Outcomes written) | all ((== Processed) . snd) written -> pure (map fst written)
        Right (Outcomes written) -> fail (T.unpack name <> " was not processed: " <> show (map snd written))
        Right (Output _) -> fail (T.unpack name <> " is not a command")
        Left refusal -> fail (T.unpack name <> " was refused: " <> show refusal)

-- | Run a command and give the identifiers of the items it wrote, in order.
news :: Desk -> Text -> [Pair] -> IO [UUID]
news d name fields = mapMaybe (parseMaybe parseJSON . at ["load", "uuid"] . toJSON) <$> write d name fields

-- | Run a command and give the identifier of the first thing it wrote.
new :: Desk -> Text -> [Pair] -> IO UUID
new d name fields = news d name fields >>= maybe (fail (T.unpack name <> " wrote nothing")) pure . firstOf

firstOf :: [a] -> Maybe a
firstOf = foldr (const . Just) Nothing

ask :: Desk -> Text -> [Pair] -> IO Value
ask d name fields =
    run d name fields >>= \case
        Right (Output answer) -> pure answer
        Right (Outcomes _) -> fail (T.unpack name <> " is not a query")
        Left refusal -> fail (T.unpack name <> " was refused: " <> show refusal)

-- | The kind of refusal a call met, if it met one.
refused :: Desk -> Text -> [Pair] -> IO (Maybe Text)
refused d name fields = either (Just . kind) (const Nothing) <$> run d name fields
  where
    kind = \case
        InvalidInput _ -> "invalid input"
        Unprocessable _ -> "unprocessable"
        NotFound _ -> "not found"

-- | What a value holds under a path of fields, or null.
at :: [Key] -> Value -> Value
at path value = foldl (\inner key -> fromMaybe Null (parseMaybe parseJSON inner >>= KM.lookup key)) value path

-- | The items of a list a value holds under a path.
rowsAt :: [Key] -> Value -> [Value]
rowsAt path = fromMaybe [] . parseMaybe parseJSON . at path

-- | The identifier of the one table of that name.
tableNamed :: Desk -> Text -> IO Value
tableNamed d name = do
    listed <- ask d "list_tables" ["named" =: name]
    case rowsAt ["tables"] listed of
        [table] -> pure (at ["id"] table)
        tables -> fail ("expected one table named " <> show name <> ", found " <> show (length tables))

-- | A column of a table under the heading a client reads.
headed :: Text -> Text -> Value
headed column heading = object ["column" =: column, "heading" =: heading]

(=:) :: Key -> Text -> Pair
key =: text = key .= text

n :: Scientific -> Value
n = Number

fires :: Text -> UUID -> Value
fires moment kind = object ["when" =: moment, "type" .= kind]

addDays, nextDayOfMonth :: Int -> Value
addDays count = object ["step" =: "add_days", "count" .= count]
nextDayOfMonth count = object ["step" =: "next_day_of_month", "count" .= count]

endOfMonth :: Value
endOfMonth = object ["step" =: "end_of_month"]

the :: Text -> Value
the side = object ["who" =: side]

named :: UUID -> Value
named agent = object ["who" =: "named", "agent" .= agent]

promise :: UUID -> (UUID, UUID) -> UUID -> Scientific -> Text -> Value
promise kind (provider, receiver) resource quantity due =
    object ["type" .= kind, "provider" .= provider, "receiver" .= receiver, "resource" .= resource, "quantity" .= n quantity, "due" =: due]
