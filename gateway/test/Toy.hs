{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

{- | A toy engine to try the gateway on: some notes one can count, read and
search, and a journal of the messages it was asked to write. Nothing in it is
REA; it only needs to be small.
-}
module Toy where

import Control.Monad (foldM)
import Data.Aeson (FromJSON, ToJSON, Value, decode, encode, object, parseJSON, (.=))
import Data.Aeson.Key (Key)
import Data.Aeson.KeyMap qualified as KM
import Data.Aeson.Types (parseMaybe)
import Data.ByteString qualified as BS
import Data.ByteString.Builder (Builder, toLazyByteString)
import Data.ByteString.Lazy qualified as BL
import Data.IORef (atomicModifyIORef', modifyIORef', newIORef, readIORef, writeIORef)
import Data.List ((!?))
import Data.Text (Text)
import Data.Text qualified as T
import Data.UUID (UUID)
import GHC.Generics (Generic)
import Gateway.App (Config (..), application)
import Gateway.Auth (token)
import Gateway.Engine (Engine (..), inMemoryEngine)
import Gateway.Operation (About (..), Closed (..), Context (..), NoInput (..), Operation, Outcome (..), Refusal (..), Registry, RegistryError, Server (..), ToSchema, callerId, command, derivedUuid, query, registry)
import Network.HTTP.Types (Method, RequestHeaders, ResponseHeaders, statusCode)
import Network.Wai (Application, Request, defaultRequest, pathInfo, requestHeaders, requestMethod, responseHeaders, responseStatus, responseToStream, setRequestBodyChunks)
import Network.Wai.Internal (ResponseReceived (..))
import Payload (Payload (..))

-- ---------------------------------------------------------------------------
-- The state and its operations
-- ---------------------------------------------------------------------------

data Toy = Toy
    { notes :: [Text]
    , journal :: [(Context, Payload)]
    -- ^ The messages written so far, each with the request that asked for it.
    }

start :: Toy
start = Toy{notes = ["buy green apples", "call the baker", "buy red apples"], journal = []}

-- | The toy engine writes any message once, and refuses to write the same one again.
write :: Context -> Toy -> Payload -> Either Text Toy
write context toy payload
    | payload `elem` map snd (journal toy) = Left "This message was already written."
    | otherwise = Right toy{journal = journal toy <> [(context, payload)]}

toyOperations :: [Operation Toy]
toyOperations = [countNotes, readNote, searchNotes, whoAsks, removeResources]

toyRegistry :: Either RegistryError (Registry Toy)
toyRegistry = registry toyOperations

-- | An input each operation accepts, by name: what the tests call it with.
examples :: [(Text, Value)]
examples =
    [ ("count_notes", object [])
    , ("read_note", object ["position" .= (2 :: Int)])
    , ("search_notes", object ["terms" .= ["apples" :: Text], "within" .= object ["from" .= (1 :: Int)]])
    , ("who_asks", object [])
    , ("remove_resources", object ["labels" .= ["shelf" :: Text]])
    ]

newtype Count = Count {count :: Int}
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed Count

countNotes :: Operation Toy
countNotes =
    query
        About
            { name = "count_notes"
            , title = "Count the notes"
            , description = "Say how many notes there are. Use it first: read_note takes a position between 1 and this count."
            }
        (\_ toy NoInput -> Right (Count (length (notes toy))))

newtype ReadNote = ReadNote {position :: Int}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed ReadNote

newtype NoteText = NoteText {text :: Text}
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed NoteText

readNote :: Operation Toy
readNote =
    query
        About
            { name = "read_note"
            , title = "Read one note"
            , description = "Give the text of the note at a position, the first being 1. A position with no note is refused: count_notes says how many there are."
            }
        (\_ toy ReadNote{position} -> maybe (Left (NotFound ("There is no note at position " <> T.pack (show position) <> "."))) (Right . NoteText) (notes toy !? (position - 1)))

data Search = Search
    { terms :: [Text]
    , limit :: Maybe Int
    , within :: Range
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Search

data Range = Range
    { from :: Int
    , upTo :: Maybe Int
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Range

newtype Found = Found {matches :: [Text]}
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed Found

searchNotes :: Operation Toy
searchNotes =
    query
        About
            { name = "search_notes"
            , title = "Search the notes"
            , description = "Give the notes that hold every term, among those at the positions asked. A range that starts before 1 is refused."
            }
        search
  where
    search :: Context -> Toy -> Search -> Either Refusal Found
    search _ toy Search{terms, limit, within = Range{from, upTo}}
        | from < 1 = Left (Unprocessable "The first note is at position 1.")
        | otherwise =
            Right . Found . maybe id take limit $
                [note | (place, note) <- zip [1 ..] (notes toy), place >= from, maybe True (place <=) upTo, all (`T.isInfixOf` note) terms]

newtype Asker = Asker {agent :: Maybe UUID}
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed Asker

whoAsks :: Operation Toy
whoAsks =
    query
        About
            { name = "who_asks"
            , title = "Say who asks"
            , description = "Give the agent that makes this request, as the proxy named it. The answer has no agent when the proxy named none."
            }
        (\context _ NoInput -> Right (Asker (callerId <$> caller context)))

newtype Remove = Remove {labels :: [Text]}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Remove

removeResources :: Operation Toy
removeResources =
    command
        About
            { name = "remove_resources"
            , title = "Remove resources"
            , description = "Ask the engine to remove one resource for each label. The same label twice in one call names the same resource, and the engine refuses the second."
            }
        (\context _ Remove{labels} -> Right [RemovedResource (derivedUuid context label) | label <- labels])

-- ---------------------------------------------------------------------------
-- The gateway over the toy
-- ---------------------------------------------------------------------------

toyServer :: Server
toyServer = Server{serverName = "toy", serverVersion = "0.0.0", instructions = "Count the notes, then read or search them."}

-- | The gateway over a toy engine, with the engine to look into.
toyGateway :: IO (Application, Engine Toy)
toyGateway = do
    engine <- inMemoryEngine write start
    (,engine) <$> serving engine

toyApp :: IO Application
toyApp = fst <$> toyGateway

-- | An engine that takes every message and never says what became of it.
silent :: Engine Toy
silent = Engine{readState = pure start, accepts = \_ current _ -> Right current, deciding = (pure start >>=), submit = \_ -> traverse (const (pure Pending))}

-- | The gateway over the toy registry on the given engine, behind the token @secret@.
serving :: Engine Toy -> IO Application
serving engine = do
    secret <- maybe (fail "the toy token is blank") pure (token "secret")
    served <- either (fail . show) pure toyRegistry
    pure (application Config{sharedToken = secret, server = toyServer} served engine)

-- ---------------------------------------------------------------------------
-- Calling an application without a network
-- ---------------------------------------------------------------------------

-- | What an application answered.
data Reply = Reply
    { status :: Int
    , headers :: ResponseHeaders
    , body :: BL.ByteString
    }

-- | Hand one request and its body to an application, and collect what it answers.
send :: Application -> Request -> BL.ByteString -> IO Reply
send app req payload = do
    chunks <- newIORef (BL.toChunks payload)
    answer <- newIORef Nothing
    _ <- app (setRequestBodyChunks (atomicModifyIORef' chunks next) req) $ \response -> do
        collected <- newIORef (mempty :: Builder)
        let (_, _, withBody) = responseToStream response
        withBody (\stream -> stream (\chunk -> modifyIORef' collected (<> chunk)) (pure ()))
        answered <- toLazyByteString <$> readIORef collected
        writeIORef answer (Just (Reply (statusCode (responseStatus response)) (responseHeaders response) answered))
        pure ResponseReceived
    readIORef answer >>= maybe (fail "the application did not answer") pure
  where
    next :: [BS.ByteString] -> ([BS.ByteString], BS.ByteString)
    next = \case
        [] -> ([], mempty)
        chunk : rest -> (rest, chunk)

asking :: Method -> [Text] -> RequestHeaders -> Request
asking method path hdrs = defaultRequest{requestMethod = method, pathInfo = path, requestHeaders = hdrs}

-- | The header that carries the toy token.
bearer :: RequestHeaders
bearer = [("Authorization", "Bearer secret")]

-- | Call an operation over HTTP, as the proxy would.
callApi :: Application -> Text -> Value -> IO Reply
callApi app operation input = send app (asking "POST" ["api", "v1", operation] bearer) (encode input)

-- | Post one JSON-RPC message to the MCP endpoint, as the proxy would, with these headers besides the token.
rpc :: Application -> RequestHeaders -> Value -> IO Reply
rpc app hdrs message = send app (asking "POST" ["mcp"] (bearer <> hdrs)) (encode message)

-- | A request of the old era: no @_meta@, no header.
legacy :: Text -> [(Key, Value)] -> Value
legacy method params = object ["jsonrpc" .= ("2.0" :: Text), "id" .= (1 :: Int), "method" .= method, "params" .= object params]

-- | Call a tool the way a client of the old era does.
callTool :: Application -> Text -> Value -> IO Reply
callTool app tool arguments = rpc app [] (legacy "tools/call" ["name" .= tool, "arguments" .= arguments])

-- | The body of a reply as JSON.
json :: Reply -> Maybe Value
json = decode . body

-- | The value found by following these keys down a JSON document.
at :: [Key] -> Value -> Maybe Value
at keys document = foldM (\value key -> parseMaybe parseJSON value >>= KM.lookup key) document keys

-- | The value at these keys in the body of a reply.
field :: [Key] -> Reply -> Maybe Value
field keys reply = json reply >>= at keys

-- | The value at these keys in the body of a reply, read as the type one expects there.
fieldAs :: (FromJSON a) => [Key] -> Reply -> Maybe a
fieldAs keys reply = field keys reply >>= parseMaybe parseJSON

-- | The tools a reply to @tools/list@ holds.
listed :: Reply -> Maybe [Value]
listed = fieldAs ["result", "tools"]

-- | The text of a tool's answer, the one piece of content it holds.
toolText :: Reply -> Maybe Text
toolText reply =
    field ["result", "content"] reply >>= parseMaybe parseJSON >>= \case
        [] -> Nothing
        [piece] -> at ["text"] piece >>= parseMaybe parseJSON
        _ : _ : _ -> Nothing
