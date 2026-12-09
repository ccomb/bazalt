{-# LANGUAGE OverloadedStrings #-}

{- | The @\/mcp@ endpoint speaks two eras of the protocol on one address.

A client of the 2026-07-28 revision opens with @server/discover@, names its
version in every request's @_meta@ and repeats it, with the method and the
tool, in headers; the endpoint checks them at the door. An older client opens
with @initialize@ and sends none of that.
-}
module ProtocolSpec (spec) where

import Data.Aeson (Value (..), object, toJSON, (.=))
import Data.Aeson.Key (Key)
import Data.ByteString qualified as BS
import Data.ByteString.Lazy qualified as BL
import Data.Text (Text)
import Data.Text.Encoding (encodeUtf8)
import Network.HTTP.Types (RequestHeaders)
import Test.Hspec
import Toy

-- | A request of the modern era, its @_meta@ naming the given version.
modern :: Text -> Text -> [(Key, Value)] -> Value
modern version method params = legacy method (("_meta", meta) : params)
  where
    meta :: Value
    meta = object ["io.modelcontextprotocol/protocolVersion" .= version, "io.modelcontextprotocol/clientCapabilities" .= object []]

-- | The headers a modern client sends with a request of that method, and tool if any.
modernHeaders :: Text -> Maybe Text -> RequestHeaders
modernHeaders method tool =
    [("MCP-Protocol-Version", "2026-07-28"), ("Mcp-Method", encodeUtf8 method), ("Accept", "application/json, text/event-stream")]
        <> [("Mcp-Name", encodeUtf8 name) | Just name <- [tool]]

-- | Post a raw body to the endpoint, with the token.
raw :: BL.ByteString -> IO Reply
raw payload = do
    app <- toyApp
    send app (asking "POST" ["mcp"] bearer) payload

-- | Post one message to a fresh endpoint.
post :: RequestHeaders -> Value -> IO Reply
post hdrs message = do
    app <- toyApp
    rpc app hdrs message

-- | The status of a reply and the code of the JSON-RPC error it carries.
refusal :: Reply -> (Int, Maybe Value)
refusal reply = (status reply, field ["error", "code"] reply)

countNotesCall :: [(Key, Value)]
countNotesCall = ["name" .= ("count_notes" :: Text), "arguments" .= object []]

spec :: Spec
spec = do
    describe "the old era" $ do
        it "opens with initialize, answered as 2025-03-26 whatever the client asked for" $ do
            reply <- post [] (legacy "initialize" ["protocolVersion" .= ("2025-11-25" :: Text), "capabilities" .= object []])
            status reply `shouldBe` 200
            field ["result", "protocolVersion"] reply `shouldBe` Just "2025-03-26"
            field ["result", "capabilities", "tools"] reply `shouldBe` Just (object [])
            field ["result", "serverInfo"] reply `shouldBe` Just (object ["name" .= ("toy" :: Text), "version" .= ("0.0.0" :: Text)])
            field ["result", "instructions"] reply `shouldBe` Just "Count the notes, then read or search them."

        it "answers a notification with 202 and no body, whatever it tells" $ do
            replies <- mapM (\told -> post [] (object ["jsonrpc" .= ("2.0" :: Text), "method" .= (told :: Text)])) ["notifications/initialized", "notifications/cancelled", "notifications/roots/list_changed"]
            map (\reply -> (status reply, body reply)) replies `shouldBe` replicate 3 (202, "")

        it "answers a message that has an id as a request, even under the name of a notification" $ do
            reply <- post [] (legacy "notifications/cancelled" [])
            field ["error", "code"] reply `shouldBe` Just (Number (-32601))

        it "answers ping with an empty result" $ do
            reply <- post [] (legacy "ping" [])
            field ["result"] reply `shouldBe` Just (object [])

        it "lists the tools, each with its title and whether it only reads" $ do
            reply <- post [("MCP-Protocol-Version", "2025-03-26")] (legacy "tools/list" [])
            fmap (map (at ["name"])) (listed reply) `shouldBe` Just (map (Just . String . fst) examples)
            fmap (map (at ["annotations", "readOnlyHint"])) (listed reply) `shouldBe` Just [Just (Bool True), Just (Bool True), Just (Bool True), Just (Bool True), Nothing]
            fmap (map (at ["annotations", "title"])) (listed reply) `shouldBe` Just [Just "Count the notes", Just "Read one note", Just "Search the notes", Just "Say who asks", Just "Remove resources"]

        it "answers as an event stream when the client accepts one, and as JSON otherwise" $ do
            stream <- post [("Accept", "application/json, text/event-stream")] (legacy "ping" [])
            plain <- post [("Accept", "application/json")] (legacy "ping" [])
            lookup "Content-Type" (headers stream) `shouldBe` Just "text/event-stream; charset=utf-8"
            BL.toStrict (body stream) `shouldSatisfy` BS.isPrefixOf "event: message\ndata: {"
            lookup "Content-Type" (headers plain) `shouldBe` Just "application/json"

        it "answers a tool call without saying the result is complete" $ do
            reply <- post [] (legacy "tools/call" countNotesCall)
            field ["result", "isError"] reply `shouldBe` Just (Bool False)
            field ["result", "resultType"] reply `shouldBe` Nothing

        it "keeps a request whose _meta names no version, such as a progress token" $ do
            reply <- post [] (legacy "tools/call" (("_meta", object ["progressToken" .= (1 :: Int)]) : countNotesCall))
            (status reply, field ["result", "resultType"] reply) `shouldBe` (200, Nothing)

    describe "the 2026-07-28 era" $ do
        it "answers server/discover with its version, tools, instructions and caching hints" $ do
            reply <- post (modernHeaders "server/discover" Nothing) (modern "2026-07-28" "server/discover" [])
            status reply `shouldBe` 200
            field ["result", "resultType"] reply `shouldBe` Just "complete"
            field ["result", "supportedVersions"] reply `shouldBe` Just (toJSON ["2026-07-28" :: Text])
            field ["result", "capabilities", "tools"] reply `shouldBe` Just (object [])
            field ["result", "instructions"] reply `shouldBe` Just "Count the notes, then read or search them."
            field ["result", "ttlMs"] reply `shouldBe` Just (Number 3600000)
            field ["result", "cacheScope"] reply `shouldBe` Just "public"
            field ["result", "_meta", "io.modelcontextprotocol/serverInfo", "name"] reply `shouldBe` Just "toy"

        it "lists the same tools as the old era, with caching hints" $ do
            old <- post [] (legacy "tools/list" [])
            new <- post (modernHeaders "tools/list" Nothing) (modern "2026-07-28" "tools/list" [])
            field ["result", "tools"] new `shouldBe` field ["result", "tools"] old
            field ["result", "resultType"] new `shouldBe` Just "complete"
            field ["result", "cacheScope"] new `shouldBe` Just "public"

        it "runs a tool, and says the result is complete even when the tool refuses" $ do
            done <- post (modernHeaders "tools/call" (Just "count_notes")) (modern "2026-07-28" "tools/call" countNotesCall)
            failed <- post (modernHeaders "tools/call" (Just "read_note")) (modern "2026-07-28" "tools/call" ["name" .= ("read_note" :: Text), "arguments" .= object ["position" .= (9 :: Int)]])
            (field ["result", "isError"] done, field ["result", "resultType"] done) `shouldBe` (Just (Bool False), Just "complete")
            (field ["result", "isError"] failed, field ["result", "resultType"] failed) `shouldBe` (Just (Bool True), Just "complete")

        it "answers in JSON, even to a client that accepts a stream" $ do
            reply <- post (modernHeaders "tools/list" Nothing) (modern "2026-07-28" "tools/list" [])
            lookup "Content-Type" (headers reply) `shouldBe` Just "application/json"

        it "refuses a version it does not speak, naming the one it does" $ do
            reply <- post (("MCP-Protocol-Version", "2099-01-01") : drop 1 (modernHeaders "tools/list" Nothing)) (modern "2099-01-01" "tools/list" [])
            refusal reply `shouldBe` (400, Just (Number (-32022)))
            field ["error", "data", "supported"] reply `shouldBe` Just (toJSON ["2026-07-28" :: Text])
            field ["error", "data", "requested"] reply `shouldBe` Just "2099-01-01"

        it "refuses headers that are missing or say something else than the body" $ do
            wrongMethod <- post (modernHeaders "tools/call" Nothing) (modern "2026-07-28" "tools/list" [])
            wrongTool <- post (modernHeaders "tools/call" (Just "read_note")) (modern "2026-07-28" "tools/call" countNotesCall)
            noVersion <- post (drop 1 (modernHeaders "tools/list" Nothing)) (modern "2026-07-28" "tools/list" [])
            map refusal [wrongMethod, wrongTool, noVersion] `shouldBe` replicate 3 (400, Just (Number (-32020)))

        it "refuses a _meta that does not say what the client can do" $ do
            reply <- post (modernHeaders "tools/list" Nothing) (legacy "tools/list" [("_meta", object ["io.modelcontextprotocol/protocolVersion" .= ("2026-07-28" :: Text)])])
            refusal reply `shouldBe` (400, Just (Number (-32602)))

        it "takes a newer version in the header alone for a modern request that lacks its _meta" $ do
            reply <- post [("MCP-Protocol-Version", "2026-07-28")] (legacy "tools/list" [])
            refusal reply `shouldBe` (400, Just (Number (-32602)))

        it "does not know the methods this revision removed, nor invented ones" $ do
            replies <- mapM (\method -> post (modernHeaders method Nothing) (modern "2026-07-28" method [])) ["ping", "initialize", "tools/invented"]
            map refusal replies `shouldBe` replicate 3 (404, Just (Number (-32601)))

    describe "a method other than POST" $
        it "is refused with 405, which tells a client there is no stream to open" $ do
            app <- toyApp
            replies <- mapM (\method -> send app (asking method ["mcp"] bearer) "") ["GET", "DELETE"]
            map status replies `shouldBe` [405, 405]
            map (lookup "Allow" . headers) replies `shouldBe` [Just "POST", Just "POST"]
            map (field ["id"]) replies `shouldBe` [Just Null, Just Null]

    describe "a request from another site's page" $ do
        it "is refused" $ do
            evil <- post [("Origin", "http://evil.example"), ("Host", "localhost:8080")] (legacy "tools/list" [])
            sandboxed <- post [("Origin", "null"), ("Host", "localhost:8080")] (legacy "tools/list" [])
            map status [evil, sandboxed] `shouldBe` [403, 403]

        it "is served when its page comes from the server's own address, or when it comes from no page" $ do
            own <- post [("Origin", "http://localhost:8080"), ("Host", "localhost:8080")] (legacy "tools/list" [])
            none <- post [("Host", "localhost:8080")] (legacy "tools/list" [])
            map status [own, none] `shouldBe` [200, 200]

    describe "the id of a request" $ do
        it "is echoed as it was written when it is a number" $ do
            reply <- raw "{\"jsonrpc\":\"2.0\",\"id\":7,\"method\":\"ping\"}"
            BL.toStrict (body reply) `shouldSatisfy` \answer -> any (`BS.isInfixOf` answer) ["\"id\":7,", "\"id\":7}"]

        it "is echoed when it is a string" $ do
            reply <- raw "{\"jsonrpc\":\"2.0\",\"id\":\"abc\",\"method\":\"ping\"}"
            field ["id"] reply `shouldBe` Just "abc"

        it "is null on the answer to a request that names none" $ do
            reply <- raw "{\"jsonrpc\":\"2.0\",\"method\":\"ping\"}"
            field ["id"] reply `shouldBe` Just Null

        it "is null on the answer to a body that is not JSON, which carries the parse error" $ do
            reply <- raw "{"
            (field ["id"] reply, field ["error", "code"] reply) `shouldBe` (Just Null, Just (Number (-32700)))

        it "is null on the answer to a batch, which the endpoint does not read" $ do
            reply <- raw "[]"
            (field ["id"] reply, field ["error", "code"] reply) `shouldBe` (Just Null, Just (Number (-32700)))

        it "is echoed on an unknown method" $ do
            reply <- raw "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"nope\"}"
            (field ["id"] reply, field ["error", "code"] reply) `shouldBe` (Just (Number 3), Just (Number (-32601)))

        it "is echoed on a tool call that is not one" $ do
            noParams <- raw "{\"jsonrpc\":\"2.0\",\"id\":9,\"method\":\"tools/call\",\"params\":5}"
            badArguments <- raw "{\"jsonrpc\":\"2.0\",\"id\":9,\"method\":\"tools/call\",\"params\":{\"name\":\"count_notes\",\"arguments\":5}}"
            map (\reply -> (field ["id"] reply, field ["error", "code"] reply)) [noParams, badArguments]
                `shouldBe` replicate 2 (Just (Number 9), Just (Number (-32602)))

        it "is echoed through a tool's own answer" $ do
            reply <- raw "{\"jsonrpc\":\"2.0\",\"id\":9,\"method\":\"tools/call\",\"params\":{\"name\":\"nope\"}}"
            (field ["id"] reply, field ["result", "isError"] reply) `shouldBe` (Just (Number 9), Just (Bool True))
