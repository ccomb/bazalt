{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE UndecidableInstances #-}

{- | The registry of operations: everything the engine can be asked, each
thing described once.

An operation is one value, built by 'query' or 'command' from a function over
ordinary Haskell types. The reading of its input, the writing of its output
and the schema of both are taken from those types, so the MCP tool and the
HTTP route that serve it cannot say something else than the function does.

Nothing here knows a protocol, nor what the state of the engine is made of.
-}
module Gateway.Operation (
    -- * Describing an operation
    Operation,
    About (..),
    query,
    command,
    reading,
    deciding,
    about,
    inputSchema,
    outputSchema,
    run,
    Run (..),

    -- * The types an operation reads and writes
    Closed (..),
    ToSchema,
    NoInput (..),

    -- * What a call is given
    Context (..),
    Caller,
    callerNamed,
    callerId,
    entering,
    callerEnters,
    RequestId (..),
    derivedUuid,
    partOf,

    -- * What a call answers
    Refusal (..),
    sentence,
    Outcome (..),
    overall,
    outcomesJson,
    outcomesField,

    -- * The registry
    OperationName,
    operationName,
    nameText,
    Registry,
    RegistryError (..),
    registry,
    operations,
    findOperation,
    Server (..),
) where

import Control.Applicative ((<|>))
import Control.Lens.Plated (transformOf)
import Control.Monad (unless, (<=<))
import Data.Aeson (FromJSON (..), Object, Options (..), ToJSON (..), Value (..), camelTo2, defaultOptions, genericParseJSON, genericToEncoding, genericToJSON, object, withObject, (.=))
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KM
import Data.Aeson.Types (GFromJSON, GToEncoding, GToJSON', Zero, parseEither, parseMaybe)
import Data.Bifunctor (first)
import Data.ByteString qualified as BS
import Data.Char (isAsciiLower, isDigit)
import Data.Data.Lens (uniplate)
import Data.Foldable (find, toList)
import Data.List (dropWhileEnd, tails)
import Data.Maybe (fromMaybe, isNothing)
import Data.OpenApi (AdditionalProperties (..), NamedSchema (..), OpenApiType (..), Schema (..), ToSchema (..))
import Data.OpenApi.Declare (runDeclare)
import Data.OpenApi.Internal.Schema (GToSchema)
import Data.OpenApi.Schema (declareSchema, fromAesonOptions, genericDeclareNamedSchema, inlineNonRecursiveSchemas)
import Data.OpenApi.Schema.Validation (validateJSON)
import Data.Proxy (Proxy (..))
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding (encodeUtf8)
import Data.Time.Clock.POSIX (POSIXTime)
import Data.Typeable (Typeable)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Data.UUID.V5 (generateNamed)
import GHC.Generics (Generic, Rep)
import Payload (Payload)
import Status (Born)

-- ---------------------------------------------------------------------------
-- Describing an operation
-- ---------------------------------------------------------------------------

{- | One thing the engine can be asked, over a state @s@. Only 'query' and
'command' build one, and 'reading' and 'deciding' keep its schemas, so they always say what its function reads and
writes.
-}
data Operation s = Operation About Value Value (Run s)

-- | What a client is told about an operation.
data About = About
    { name :: Text
    -- ^ The name it is called by, in snake_case. 'registry' refuses any other.
    , title :: Text
    -- ^ One line, for a list of operations.
    , description :: Text
    -- ^ Written for a model: when to use it, what usually comes next, what is refused.
    }

{- | How an operation runs, on an input already known to be JSON. Neither way
writes anything: a command says which messages it wants written. Both are
given the context of the request: an answer may depend on who asks, and when.
-}
data Run s
    = Query (Context -> s -> Value -> Either Refusal Value)
    | Command (Context -> s -> Value -> Either Refusal [Payload])

about :: Operation s -> About
about (Operation described _ _ _) = described

-- | The JSON Schema of the input, an object that takes no other field than those it names.
inputSchema :: Operation s -> Value
inputSchema (Operation _ input _ _) = input

-- | The JSON Schema of the output. A command's is the outcome of each message it asked to write.
outputSchema :: Operation s -> Value
outputSchema (Operation _ _ output _) = output

run :: Operation s -> Run s
run (Operation _ _ _ how) = how

-- | An operation that reads the state and answers.
query :: forall s i o. (FromJSON i, ToSchema i, ToJSON o, ToSchema o) => About -> (Context -> s -> i -> Either Refusal o) -> Operation s
query described answer =
    Operation described (asClientReads input) (toJSON (closedSchema (Proxy @o))) $
        Query (\context state -> fmap toJSON . answer context state <=< decodeInput input)
  where
    input :: Shape
    input = shapeOf (Proxy @i)

{- | An operation that changes the state. Its function decides which messages
to write and writes none: the engine does, and answers what became of each.
Every identifier it needs comes from 'derivedUuid', which keeps it a function.
-}
command :: forall s i. (FromJSON i, ToSchema i) => About -> (Context -> s -> i -> Either Refusal [Payload]) -> Operation s
command described decide =
    Operation described (asClientReads input) outcomesSchema $
        Command (\context state -> decide context state <=< decodeInput input)
  where
    input :: Shape
    input = shapeOf (Proxy @i)

-- | The same operation, whose answer is read from the state seen that way. A command is left as it is.
reading :: (s -> s) -> Operation s -> Operation s
reading seen (Operation described input output how) = Operation described input output $ case how of
    Query answer -> Query (\context -> answer context . seen)
    Command decide -> Command decide

-- | The same operation, which decides on the state seen that way for its input. A query is left as it is.
deciding :: (Context -> Value -> s -> s) -> Operation s -> Operation s
deciding seen (Operation described input output how) = Operation described input output $ case how of
    Query answer -> Query answer
    Command decide -> Command (\context state given -> decide context (seen context given state) given)

-- ---------------------------------------------------------------------------
-- From a type to its schema and its reading
-- ---------------------------------------------------------------------------

{- | The schema of a type as a client needs it: in one piece, and with every
object refusing the fields it does not name. A type that contains itself
cannot be written in one piece, and keeps a reference 'registry' refuses.
-}
closedSchema :: (ToSchema a) => Proxy a -> Schema
closedSchema proxy = transformOf uniplate close (inlineNonRecursiveSchemas definitions declared)
  where
    (definitions, declared) = runDeclare (declareSchema proxy) mempty
    -- A map keeps the schema of its values, which is what it says of other fields.
    close :: Schema -> Schema
    close schema
        | _schemaType schema == Just OpenApiObject && isNothing (_schemaAdditionalProperties schema) =
            schema{_schemaAdditionalProperties = Just (AdditionalPropertiesAllowed False)}
        | otherwise = schema

-- | The schema of an input type, as the validator reads it and as a client does.
data Shape = Shape Schema Value

asClientReads :: Shape -> Value
asClientReads (Shape _ written) = written

-- | The shape of an input type. Its JSON names its properties even when it has none: some clients refuse one that does not.
shapeOf :: (ToSchema a) => Proxy a -> Shape
shapeOf proxy = Shape schema (maybe written (Object . KM.insertWith (\_ present -> present) "properties" (object [])) (as written))
  where
    schema :: Schema
    schema = closedSchema proxy
    written :: Value
    written = toJSON schema

{- | Read an input, in three steps that each say what is wrong in their own
words. A field the schema does not name, or one it requires and does not
find, comes first: those are the commonest mistakes. The type then reads the
input, and says where a fault is. The schema last checks what the type's own
reading may have let through.
-}
decodeInput :: (FromJSON i) => Shape -> Value -> Either Refusal i
decodeInput (Shape schema written) value = do
    unless (null misnamed) (Left (InvalidInput (T.unwords misnamed)))
    input <- first (InvalidInput . ("The input could not be read. " <>) . sentenceEnd . T.pack) (parseEither parseJSON value)
    unless (null faults) (Left (InvalidInput ("The input does not match the input schema: " <> sentenceEnd (T.intercalate "; " faults))))
    pure input
  where
    misnamed :: [Text]
    misnamed = fieldFaults written value
    faults :: [Text]
    faults = map T.pack (validateJSON mempty schema value)
    sentenceEnd :: Text -> Text
    sentenceEnd text = T.dropWhileEnd (== '.') text <> "."

{- | A sentence for each field of an input that its schema does not name, and
for each one the schema requires and the input lacks, wherever it is nested.
-}
fieldFaults :: Value -> Value -> [Text]
fieldFaults schema input = fromMaybe [] (inObject <|> inArray)
  where
    inObject :: Maybe [Text]
    inObject = do
        described <- as @Object schema
        properties <- KM.lookup "properties" described >>= as
        given <- as input
        pure $
            [missing key | key <- fromMaybe [] (KM.lookup "required" described >>= as), not (KM.member key given)]
                <> concat [maybe [unknown (KM.keys properties) key] (`fieldFaults` value) (KM.lookup key properties) | (key, value) <- KM.toList given]
    inArray :: Maybe [Text]
    inArray = concatMap . fieldFaults <$> (as schema >>= KM.lookup "items") <*> as @[Value] input
    missing :: KM.Key -> Text
    missing key = "The field \"" <> Key.toText key <> "\" is required and is missing."
    unknown :: [KM.Key] -> KM.Key -> Text
    unknown known key = "The field \"" <> Key.toText key <> "\" is not one this operation knows. " <> expected
      where
        expected :: Text
        expected
            | null known = "No field is expected there."
            | otherwise = "The fields there are: " <> T.intercalate ", " (map Key.toText known) <> "."

-- | Any JSON value read as the type one expects of it, or nothing.
as :: (FromJSON a) => Value -> Maybe a
as = parseMaybe parseJSON

{- | Derive through this the JSON reading, the JSON writing and the schema of
a record, so that the three come from its one declaration and agree: fields
in snake_case, and an input with a field the record does not have refused
rather than read without it.

@
data AddNotes = AddNotes {notes :: [Text], tag :: Maybe Text, author :: Author}
    deriving stock (Generic)
    deriving (FromJSON, ToJSON, ToSchema) via Closed AddNotes
@
-}
newtype Closed a = Closed a

closedOptions :: Options
closedOptions =
    defaultOptions
        { fieldLabelModifier = snakeCase
        , constructorTagModifier = snakeCase
        , rejectUnknownFields = True
        , omitNothingFields = True
        }
  where
    -- A field named after a reserved word ends with an underscore, which the wire does not need.
    snakeCase :: String -> String
    snakeCase = camelTo2 '_' . dropWhileEnd (== '_')

instance (Generic a, GFromJSON Zero (Rep a)) => FromJSON (Closed a) where
    parseJSON = fmap Closed . genericParseJSON closedOptions

instance (Generic a, GToJSON' Value Zero (Rep a), GToEncoding Zero (Rep a)) => ToJSON (Closed a) where
    toJSON (Closed a) = genericToJSON closedOptions a
    toEncoding (Closed a) = genericToEncoding closedOptions a

instance (Typeable a, Generic a, GToSchema (Rep a)) => ToSchema (Closed a) where
    declareNamedSchema _ = genericDeclareNamedSchema (fromAesonOptions closedOptions) (Proxy @a)

-- | The input of an operation that needs none: an object with no field.
data NoInput = NoInput
    deriving (Eq, Show)

instance FromJSON NoInput where
    parseJSON = withObject "an object with no field" (const (pure NoInput))

instance ToSchema NoInput where
    declareNamedSchema _ = pure (NamedSchema Nothing mempty{_schemaType = Just OpenApiObject})

-- ---------------------------------------------------------------------------
-- What a call is given
-- ---------------------------------------------------------------------------

-- | What an operation knows of the request it answers.
data Context = Context
    { caller :: Maybe Caller
    -- ^ Who asks, when the proxy in front of the engine says so.
    , request :: RequestId
    , arrivedAt :: POSIXTime
    -- ^ When the request arrived.
    }
    deriving (Eq, Show)

{- | The REA agent that makes a request, as the proxy in front of the engine
names it: by its identifier. The facts the request writes name it as their
author (ADR 0020). The proxy may also say that what this agent enters is
only proposed, or counts without waiting for a person (ADR 0035). The gateway does not know the agents: whether this one
exists is checked with the rest of the journal.
-}
data Caller = Caller UUID (Maybe Born)
    deriving (Eq, Ord, Show)

-- | A caller, when the text is the identifier of an agent. What it enters counts as it is.
callerNamed :: Text -> Maybe Caller
callerNamed = fmap (`Caller` Nothing) . UUID.fromText . T.strip

callerId :: Caller -> UUID
callerId (Caller agent _) = agent

-- | The same agent, whose events, commitments and contracts are entered at that status (ADR 0035).
entering :: Born -> Caller -> Caller
entering status (Caller agent _) = Caller agent (Just status)

-- | The status at which what the caller enters is entered, when the proxy says one.
callerEnters :: Caller -> Maybe Born
callerEnters (Caller _ status) = status

-- | The identifier of one request, drawn once when it arrives.
newtype RequestId = RequestId UUID
    deriving (Eq, Ord, Show)

{- | An identifier a command needs, made from the request's own and a label:
the same request and the same label always give the same identifier, so a
command that names what it creates is still a function.
-}
derivedUuid :: Context -> Text -> UUID
derivedUuid Context{request = RequestId root} = partOf root

-- | The identifier of a part of something, made from the identifier of the whole and a label.
partOf :: UUID -> Text -> UUID
partOf whole = generateNamed whole . BS.unpack . encodeUtf8

-- ---------------------------------------------------------------------------
-- What a call answers
-- ---------------------------------------------------------------------------

{- | Why an operation does not answer. Each carries a sentence saying what is
wrong; 'sentence' adds what to do about it.
-}
data Refusal
    = -- | The input cannot be read, or says something its schema does not allow.
      InvalidInput Text
    | -- | The input is sound and the engine will not do what it asks.
      Unprocessable Text
    | -- | The input names something that does not exist.
      NotFound Text
    deriving (Eq, Show)

-- | A refusal as the caller reads it: what is wrong, then what to do next.
sentence :: Refusal -> Text
sentence refusal = case refusal of
    InvalidInput what -> what <> " Correct the input to match the operation's input schema, then send it again."
    Unprocessable why -> why <> " Nothing was written. Change the request before sending it again."
    NotFound what -> what <> " Check the identifier, or list what exists, then ask again."

-- | What became of one message a command asked the engine to write.
data Outcome
    = Processed
    | -- | Refused, with the engine's reason.
      Refused Text
    | -- | No answer came in time: the message may still be processed.
      Pending
    deriving (Eq, Show)

-- | What became of a command as a whole: refused if any of its messages was, pending if any still is, processed when all are.
overall :: [Outcome] -> Outcome
overall outcomes = fromMaybe Processed (find isRefused outcomes <|> find (== Pending) outcomes)
  where
    isRefused :: Outcome -> Bool
    isRefused outcome = case outcome of
        Processed -> False
        Refused _ -> True
        Pending -> False

-- | The messages of a command in the order it gave them, each with its outcome: the output of every command.
outcomesJson :: [(Payload, Outcome)] -> Object
outcomesJson written = KM.singleton "outcomes" (toJSON (map line written))
  where
    line :: (Payload, Outcome) -> Value
    line (payload, outcome) = object (("payload" .= payload) : fields outcome)
    fields :: Outcome -> [(KM.Key, Value)]
    fields outcome =
        ("outcome" .= outcomeWord outcome) : case outcome of
            Processed -> []
            Refused why -> ["reason" .= why]
            Pending -> ["reason" .= ("No answer came in time. The fact was sent and may still be written: do not send it again, read the state later to see what became of it." :: Text)]

outcomeWord :: Outcome -> Text
outcomeWord outcome = case outcome of
    Processed -> "processed"
    Refused _ -> "refused"
    Pending -> "pending"

-- | The schema of what 'outcomesJson' writes.
outcomesSchema :: Value
outcomesSchema = closedObject [outcomesField] ["outcomes"]

{- | The one field 'outcomesJson' writes, with its schema: for the schema of
an answer that carries the outcomes beside something else.
-}
outcomesField :: (KM.Key, Value)
outcomesField =
    "outcomes"
        .= object
            [ "type" .= ("array" :: Text)
            , "description" .= ("One entry for each message the command asked to write, in order." :: Text)
            , "items"
                .= closedObject
                    [ "payload" .= object ["description" .= ("The message, as the journal holds it." :: Text)]
                    , "outcome" .= object ["type" .= ("string" :: Text), "enum" .= map outcomeWord [Processed, Refused "", Pending]]
                    , "reason" .= object ["type" .= ("string" :: Text), "description" .= ("Why the engine refused the message, or what to do about one that has no answer yet." :: Text)]
                    ]
                    ["payload", "outcome"]
            ]

-- | The schema of an object with these fields and no other, of which these are required.
closedObject :: [(KM.Key, Value)] -> [Text] -> Value
closedObject properties required =
    object ["type" .= ("object" :: Text), "properties" .= object properties, "required" .= required, "additionalProperties" .= False]

-- ---------------------------------------------------------------------------
-- The registry
-- ---------------------------------------------------------------------------

-- | The name of an operation: lowercase words and digits joined by underscores, short enough for every client.
newtype OperationName = OperationName Text
    deriving (Eq, Ord, Show)

operationName :: Text -> Maybe OperationName
operationName text
    | T.length text <= 64 && startsWithLetter && all isWord (T.splitOn "_" text) = Just (OperationName text)
    | otherwise = Nothing
  where
    startsWithLetter :: Bool
    startsWithLetter = maybe False (isAsciiLower . fst) (T.uncons text)
    isWord :: Text -> Bool
    isWord word = not (T.null word) && T.all (\c -> isAsciiLower c || isDigit c) word

nameText :: OperationName -> Text
nameText (OperationName text) = text

-- | The operations a gateway serves, each under its checked name.
newtype Registry s = Registry [(OperationName, Operation s)]

-- | Why a list of operations cannot be served.
data RegistryError
    = -- | The name is not in snake_case.
      InvalidName Text
    | -- | Two operations have this name.
      DuplicateName OperationName
    | -- | The input type of this operation is not a record with named fields, so no client can fill it by field.
      InputNotAnObject OperationName
    | -- | A type of this operation contains itself, so its schema cannot be written in one piece.
      RecursiveSchema OperationName
    deriving (Eq, Show)

-- | The registry of these operations, in this order, unless one of them cannot be served.
registry :: forall s. [Operation s] -> Either RegistryError (Registry s)
registry = fmap Registry . unique <=< traverse checked
  where
    checked :: Operation s -> Either RegistryError (OperationName, Operation s)
    checked operation = maybe (Left (InvalidName declared)) servable (operationName declared)
      where
        declared :: Text
        declared = name (about operation)
        servable :: OperationName -> Either RegistryError (OperationName, Operation s)
        servable named
            | not (isRecordSchema (inputSchema operation)) = Left (InputNotAnObject named)
            | any hasReference [inputSchema operation, outputSchema operation] = Left (RecursiveSchema named)
            | otherwise = Right (named, operation)
    unique :: [(OperationName, Operation s)] -> Either RegistryError [(OperationName, Operation s)]
    unique entries = maybe (Right entries) (Left . DuplicateName) (firstRepeated (map fst entries))

firstRepeated :: (Eq a) => [a] -> Maybe a
firstRepeated items = fst <$> find (uncurry elem) (zip items (drop 1 (tails items)))

{- | Whether a schema is that of a record: an object that names its fields
and takes no other. A map is an object too, and names none.
-}
isRecordSchema :: Value -> Bool
isRecordSchema schema = case schema of
    Object fields -> KM.lookup "type" fields == Just (String "object") && KM.lookup "additionalProperties" fields == Just (Bool False)
    Array _ -> False
    String _ -> False
    Number _ -> False
    Bool _ -> False
    Null -> False

hasReference :: Value -> Bool
hasReference schema = case schema of
    Object fields -> KM.member "$ref" fields || any hasReference fields
    Array items -> any hasReference (toList items)
    String _ -> False
    Number _ -> False
    Bool _ -> False
    Null -> False

operations :: Registry s -> [(OperationName, Operation s)]
operations (Registry entries) = entries

-- | The operation a client calls by this name, if the registry has one.
findOperation :: Text -> Registry s -> Maybe (Operation s)
findOperation called (Registry entries) = operationName called >>= (`lookup` entries)

{- | How a gateway presents itself to its clients, whatever the protocol.
Several instances may be connected to the same assistant: the name is how it
tells them apart.
-}
data Server = Server
    { serverName :: Text
    , serverVersion :: Text
    , instructions :: Text
    -- ^ Written for a model: what the operations are for and in which order to use them.
    }
