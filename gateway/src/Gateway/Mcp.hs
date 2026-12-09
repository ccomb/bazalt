{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The MCP (Model Context Protocol) endpoint, over Streamable HTTP: every
operation of the registry as a tool.

It speaks two eras of the protocol on the same address. A client of the
2026-07-28 revision opens with @server/discover@ and says its version in every
request; an older client opens with @initialize@ and is answered as 2025-03-26.
POST carries every request; anything else is refused with 405. The endpoint
keeps nothing between two requests, and so names no session.

The JSON-RPC core is adapted from the MCP server of VoLCA, by the same author
(@src\/API\/MCP.hs@, Apache-2.0).
-}
module Gateway.Mcp (mcpApp) where

import Control.Monad (when, (>=>))
import Data.Aeson (FromJSON (..), Object, ToJSON (..), Value (..), eitherDecode, encode, object, withObject, (.:), (.:?), (.=))
import Data.Aeson.Key (Key)
import Data.Aeson.KeyMap qualified as KM
import Data.Aeson.Types (Pair, parseMaybe)
import Data.Bifunctor (first)
import Data.ByteString qualified as BS
import Data.ByteString.Lazy qualified as BSL
import Data.Maybe (fromMaybe, isNothing)
import Data.String (fromString)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding qualified as TE
import Gateway.Auth (callerOf)
import Gateway.Engine (Answer (..), Engine, execute, newContext)
import Gateway.Operation (About (..), Operation, OperationName, Outcome (..), Refusal, Registry, Run (..), Server (..), about, findOperation, inputSchema, nameText, operations, outcomesJson, overall, run, sentence)
import Network.HTTP.Types (Status, hContentType, methodPost, status200, status202, status400, status403, status404, status405)
import Network.HTTP.Types.Header (HeaderName, RequestHeaders, hAccept, hAllow, hHost, hOrigin)
import Network.Wai (Application, Response, requestHeaders, requestMethod, responseLBS, strictRequestBody)

-- ---------------------------------------------------------------------------
-- JSON-RPC 2.0
-- ---------------------------------------------------------------------------

{- | The id a client sent with a request, carried back on its answer so the
client can pair the two. The gateway never reads it, so whatever JSON came in
goes back out.
-}
newtype RpcId = RpcId Value

instance ToJSON RpcId where
    toJSON (RpcId v) = v

-- | The id of an answer to a request that could not be read, or named none.
noId :: RpcId
noId = RpcId Null

data RpcRequest = RpcRequest
    { rpcId :: Maybe RpcId
    -- ^ None for a notification.
    , rpcMethod :: Text
    , rpcParams :: Maybe Value
    }

instance FromJSON RpcRequest where
    parseJSON = withObject "RpcRequest" $ \v ->
        RpcRequest
            <$> (fmap RpcId <$> v .:? "id")
            <*> v .: "method"
            <*> v .:? "params"

-- | The id an answer to this request carries: the one it sent, or null when it sent none.
answerId :: RpcRequest -> RpcId
answerId = fromMaybe noId . rpcId

rpcResult :: RpcId -> Object -> Value
rpcResult rid result = object ["jsonrpc" .= ("2.0" :: Text), "id" .= rid, "result" .= result]

rpcError :: RpcId -> Int -> Text -> Value
rpcError rid code message = rpcErrorWith rid code message []

-- | A JSON-RPC error that carries data along with its message.
rpcErrorWith :: RpcId -> Int -> Text -> [Pair] -> Value
rpcErrorWith rid code message details =
    object
        [ "jsonrpc" .= ("2.0" :: Text)
        , "id" .= rid
        , "error" .= object (["code" .= code, "message" .= message] <> ["data" .= object details | not (null details)])
        ]

{- | What a method answers, before it is written for the era of its request:
the fields of a result, or a protocol error. A tool that refuses is a result:
the protocol worked, the tool said no.
-}
data Reply = Result Object | Failure Int Text

toolError :: Text -> Reply
toolError message = Result (KM.fromList ["content" .= [object ["type" .= ("text" :: Text), "text" .= message]], "isError" .= True])

toolSuccess :: Value -> Reply
toolSuccess output = Result (KM.fromList ["content" .= [object ["type" .= ("text" :: Text), "text" .= jsonText output]], "isError" .= False])

jsonText :: Value -> Text
jsonText = TE.decodeUtf8Lenient . BSL.toStrict . encode

-- | Any JSON value read as the type one expects of it, or nothing.
as :: (FromJSON a) => Value -> Maybe a
as = parseMaybe parseJSON

-- ---------------------------------------------------------------------------
-- The endpoint
-- ---------------------------------------------------------------------------

-- | The @\/mcp@ endpoint of a gateway that serves this registry on this engine.
mcpApp :: Server -> Registry s -> Engine s -> Application
mcpApp server registry engine req respond
    | not (sameOrigin hdrs) =
        respond (jsonResponse status403 (rpcError noId (-32600) "Requests from another site's page are refused."))
    | requestMethod req == methodPost = do
        body <- strictRequestBody req
        either respond (serve >=> respond) (readCall (framingOf hdrs) hdrs body)
    -- Everything else, GET included. A GET opens the stream a server uses to
    -- speak first; the gateway never does, and answering it with a stream that
    -- closes at once reads to a client as a dropped connection, which it
    -- reconnects, forever. 405 says there is no stream to open, and the client
    -- stops asking.
    | otherwise =
        respond
            $ responseLBS
                status405
                [(hContentType, "application/json"), (hAllow, "POST")]
            $ encode
            $ rpcError noId (-32700) "Method not allowed"
  where
    hdrs :: RequestHeaders
    hdrs = requestHeaders req
    serve :: Call -> IO Response
    serve (Call era method rpcReq) = do
        reply <- fmap (written era (answerId rpcReq)) <$> answer method rpcReq
        pure $ case era of
            Legacy -> legacyResponse (framingOf hdrs) reply
            Modern -> maybe (responseLBS status202 [] "") (jsonResponse status200) reply
    answer :: McpMethod -> RpcRequest -> IO (Maybe Reply)
    answer method rpcReq = case method of
        Initialize -> pure (Just (Result (initializeResult server)))
        Notification -> pure Nothing
        Ping -> pure (Just (Result mempty))
        Discover -> pure (Just (Result (discoverResult server)))
        ListTools era -> pure (Just (Result (KM.fromList (("tools" .= toolDefinitions registry) : cachingHints era))))
        CallTool -> Just <$> callTool registry engine hdrs rpcReq
    -- Every result of the modern era says whether it is complete and which
    -- server gave it. The union keeps the result's own keys.
    written :: Era -> RpcId -> Reply -> Value
    written era rid = \case
        Failure code message -> rpcError rid code message
        Result fields -> rpcResult rid $ case era of
            Legacy -> fields
            Modern -> fields <> KM.fromList ["resultType" .= ("complete" :: Text), "_meta" .= object ["io.modelcontextprotocol/serverInfo" .= serverInfo server]]

-- | A POST read and checked: the era it belongs to, the method it asks, and the request.
data Call = Call Era McpMethod RpcRequest

{- | Read a POST body and check it at the door, or give the answer that
refuses it: a body that is not JSON, a modern request whose version or
headers do not hold, a method its era does not know.
-}
readCall :: Framing -> RequestHeaders -> BSL.ByteString -> Either Response Call
readCall framing hdrs body = do
    rpcReq <- first notJson (eitherDecode body)
    era <- first (jsonResponse status400 . rejectionReply (answerId rpcReq)) (classify hdrs rpcReq)
    method <- maybe (Left (unknown era rpcReq)) Right (methodOf era rpcReq)
    pure (Call era method rpcReq)
  where
    notJson :: String -> Response
    notJson err = legacyResponse PlainJson (Just (rpcError noId (-32700) (T.pack ("Parse error: " ++ err))))
    unknown :: Era -> RpcRequest -> Response
    unknown era rpcReq = case era of
        Legacy -> legacyResponse framing (Just notFound)
        Modern -> jsonResponse status404 notFound
      where
        notFound :: Value
        notFound = rpcError (answerId rpcReq) (-32601) ("Method not found: " <> rpcMethod rpcReq)

-- | How an answer of the old era is sent: as the client's @Accept@ asks.
data Framing = EventStream | PlainJson

framingOf :: RequestHeaders -> Framing
framingOf hdrs
    | "text/event-stream" `BS.isInfixOf` fromMaybe "" (lookup hAccept hdrs) = EventStream
    | otherwise = PlainJson

jsonResponse :: Status -> Value -> Response
jsonResponse status v =
    responseLBS
        status
        [(hContentType, "application/json"), ("X-Content-Type-Options", "nosniff")]
        (encode v)

{- | An answer in the 2025-03-26 era: as an event stream when the client asked
for one, and 202 with no body for a notification.
-}
legacyResponse :: Framing -> Maybe Value -> Response
legacyResponse framing = \case
    Nothing -> responseLBS status202 [(hContentType, "application/json")] ""
    Just v -> case framing of
        EventStream ->
            responseLBS
                status200
                [ (hContentType, "text/event-stream; charset=utf-8")
                , ("Cache-Control", "no-cache")
                , ("Connection", "keep-alive")
                ]
                ("event: message\ndata: " <> encode v <> "\n\n")
        PlainJson -> jsonResponse status200 v

-- ---------------------------------------------------------------------------
-- Protocol eras
-- ---------------------------------------------------------------------------

-- | The protocol revision of the modern era, the only one of that era served.
modernVersion :: Text
modernVersion = "2026-07-28"

-- | The revision every client of the old era is answered in, whichever it asked for.
legacyVersion :: Text
legacyVersion = "2025-03-26"

-- | The revisions answered in the old era.
legacyVersions :: [Text]
legacyVersions = ["2024-11-05", "2025-03-26", "2025-06-18", "2025-11-25"]

{- | The era a request belongs to. The endpoint takes it from 'classify'
alone, so a modern request that reaches a tool has had its version and
headers checked.
-}
data Era = Legacy | Modern

-- | Why a request of the modern era is refused before anything reads it.
data Rejection
    = -- | The revision it asks for, which this server does not speak.
      UnsupportedVersion Text
    | -- | The header that is missing or says something else than the body.
      HeaderMismatch Text
    | -- | What the request's @_meta@ lacks.
      MalformedMeta Text

{- | Tell the era of a request, checking a modern one at the door.

A request is of the old era when it names no version in @_meta@ and its
@MCP-Protocol-Version@ header, if any, names an older revision: an old client
may put other keys in @_meta@, and may send no header at all. Anything else is
a modern request, whose @_meta@, version and headers must agree.
-}
classify :: RequestHeaders -> RpcRequest -> Either Rejection Era
classify hdrs req
    | isNothing metaVersion && maybe True (`elem` legacyVersions) (header "MCP-Protocol-Version") = Right Legacy
    | otherwise = Modern <$ checked
  where
    header :: HeaderName -> Maybe Text
    header n = TE.decodeUtf8Lenient <$> lookup n hdrs
    params :: Object
    params = fromMaybe mempty (rpcParams req >>= as)
    meta :: Object
    meta = fromMaybe mempty (KM.lookup "_meta" params >>= as)
    metaVersion :: Maybe Text
    metaVersion = KM.lookup "io.modelcontextprotocol/protocolVersion" meta >>= as
    agrees :: Text -> Text -> Either Rejection ()
    agrees name expected
        | header (fromString (T.unpack name)) == Just expected = Right ()
        | otherwise = Left (HeaderMismatch name)
    checked :: Either Rejection ()
    checked = do
        version <- maybe (Left (MalformedMeta "params._meta names no io.modelcontextprotocol/protocolVersion.")) Right metaVersion
        when (isNothing (KM.lookup "io.modelcontextprotocol/clientCapabilities" meta >>= as @Object)) $
            Left (MalformedMeta "params._meta carries no io.modelcontextprotocol/clientCapabilities.")
        when (version /= modernVersion) (Left (UnsupportedVersion version))
        agrees "MCP-Protocol-Version" version
        agrees "Mcp-Method" (rpcMethod req)
        -- shortcut: Mcp-Name is compared as sent, never Base64-decoded; tool names are plain ASCII, which no client encodes.
        maybe (Right ()) (agrees "Mcp-Name") (lookup (rpcMethod req) namingFields >>= (`KM.lookup` params) >>= as)
    -- The field of the body that the Mcp-Name header repeats, for the methods that have one.
    namingFields :: [(Text, Key)]
    namingFields = [("tools/call", "name")]

-- | The error that refuses a request of the modern era, sent with a 400.
rejectionReply :: RpcId -> Rejection -> Value
rejectionReply rid = \case
    UnsupportedVersion asked ->
        rpcErrorWith rid (-32022) "Unsupported protocol version" ["supported" .= [modernVersion], "requested" .= asked]
    HeaderMismatch name ->
        rpcError rid (-32020) ("The header " <> name <> " is missing or does not match the request body.")
    MalformedMeta what -> rpcError rid (-32602) what

{- | Whether a request may come from where it says. A page of another site
can make a browser post to a server on the reader's own machine; its @Origin@
then names that site, not the address the request was sent to. A request with
no @Origin@ comes from no page: an assistant, a script.
-}
sameOrigin :: RequestHeaders -> Bool
sameOrigin hdrs = case lookup hOrigin hdrs of
    Nothing -> True
    Just origin -> Just (authority origin) == (T.toLower . TE.decodeUtf8Lenient <$> lookup hHost hdrs)
  where
    -- "null", sent by a sandboxed page, has no scheme and so matches no host.
    authority :: BS.ByteString -> Text
    authority = T.drop 3 . snd . T.breakOn "://" . T.toLower . TE.decodeUtf8Lenient

{- | How long a client may keep the tool list and the discovery answer, and
for whom: both change only when the server restarts, and are the same for
every caller.
-}
cachingHints :: Era -> [Pair]
cachingHints = \case
    Legacy -> []
    Modern -> ["ttlMs" .= (3600000 :: Int), "cacheScope" .= ("public" :: Text)]

-- ---------------------------------------------------------------------------
-- Methods
-- ---------------------------------------------------------------------------

{- | The methods served. Only 'methodOf' names one, from the era of the
request: a modern request never reaches @initialize@, an old one never
@server/discover@, and the tool list knows which era it answers.
-}
data McpMethod = Initialize | Notification | Ping | Discover | ListTools Era | CallTool

methodOf :: Era -> RpcRequest -> Maybe McpMethod
methodOf era req
    | notifies = Just Notification
    | otherwise = lookup (rpcMethod req) (common <> eraOnly)
  where
    common :: [(Text, McpMethod)]
    common = [("tools/list", ListTools era), ("tools/call", CallTool)]
    eraOnly :: [(Text, McpMethod)]
    eraOnly = case era of
        Legacy -> [("initialize", Initialize), ("ping", Ping)]
        Modern -> [("server/discover", Discover)]
    -- A message with no id asks for no answer. The transport of the old era
    -- wants it taken with a 202 whatever it tells: that the client is ready,
    -- that it gave up a request, that its roots changed.
    notifies :: Bool
    notifies = case era of
        Legacy -> isNothing (rpcId req) && "notifications/" `T.isPrefixOf` rpcMethod req
        Modern -> False

-- | The answer to @initialize@, the opening of a client of the old era.
initializeResult :: Server -> Object
initializeResult server =
    KM.fromList
        [ "protocolVersion" .= legacyVersion
        , "capabilities" .= object ["tools" .= object []]
        , "serverInfo" .= serverInfo server
        , "instructions" .= instructions server
        ]

-- | The answer to @server/discover@, the opening of a client of the modern era.
discoverResult :: Server -> Object
discoverResult server =
    KM.fromList $
        [ "supportedVersions" .= [modernVersion]
        , "capabilities" .= object ["tools" .= object []]
        , "instructions" .= instructions server
        ]
            <> cachingHints Modern

serverInfo :: Server -> Value
serverInfo server = object ["name" .= serverName server, "version" .= serverVersion server]

-- | The tools a client is told of: one for each operation of the registry, described by it alone.
toolDefinitions :: forall s. Registry s -> [Value]
toolDefinitions = map tool . operations
  where
    tool :: (OperationName, Operation s) -> Value
    tool (named, operation) =
        object
            [ "name" .= nameText named
            , "description" .= description (about operation)
            , "inputSchema" .= inputSchema operation
            , "annotations" .= object (hints operation)
            ]
    hints :: Operation s -> [Pair]
    hints operation =
        ("title" .= title (about operation)) : case run operation of
            Query _ -> ["readOnlyHint" .= True]
            Command _ -> []

{- | Answer @tools/call@: run the operation the call names on the arguments it
gives. An unknown name, an input the operation refuses and a message the
engine refuses are all the tool's answer, said in a sentence; only a call
that is not one is a protocol error.
-}
callTool :: Registry s -> Engine s -> RequestHeaders -> RpcRequest -> IO Reply
callTool registry engine hdrs req = either pure id $ do
    (name, arguments) <- maybe (Left (Failure (-32602) "Invalid params: expected {name, arguments}")) Right (rpcParams req >>= as >>= nameAndArguments)
    operation <- maybe (Left (toolError ("There is no tool named " <> name <> ". Ask tools/list for the tools this server has."))) Right (findOperation name registry)
    caller <- first toolError (callerOf hdrs)
    pure (toolAnswer <$> (newContext caller >>= \context -> execute engine context operation (Object arguments)))
  where
    -- A call may leave its arguments out; arguments that are not an object are not a call.
    nameAndArguments :: Object -> Maybe (Text, Object)
    nameAndArguments params = (,) <$> (KM.lookup "name" params >>= as) <*> maybe (Just mempty) as (KM.lookup "arguments" params)

toolAnswer :: Either Refusal Answer -> Reply
toolAnswer = \case
    Left refusal -> toolError (sentence refusal)
    Right (Output output) -> toolSuccess output
    Right (Outcomes messages) -> case overall (map snd messages) of
        Processed -> toolSuccess (Object (outcomesJson messages))
        Pending -> toolSuccess (Object (outcomesJson messages))
        Refused _ -> toolError ("The engine refused at least one message of this command. Here is each message with its outcome; those marked processed were written. " <> jsonText (Object (outcomesJson messages)))
