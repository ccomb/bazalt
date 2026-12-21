{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

{- | Who may call the gateway, and for whom.

The gateway does not know its users: a proxy in front of it does
(@docs\/adr\/0012@). The proxy proves it is the proxy with one shared token,
and names the REA agent that makes each request in a header. The header is
believed because the token was checked first.
-}
module Gateway.Auth (
    Token,
    token,
    bearerAuth,
    callerHeader,
    callerOf,
    ErrorCode (..),
    codeText,
    errorFields,
) where

import Control.Monad ((<=<))
import Data.Aeson (Object, encode, object, (.=))
import Data.Aeson.KeyMap qualified as KM
import Data.Bits (xor, (.|.))
import Data.ByteString (ByteString)
import Data.ByteString qualified as BS
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding (decodeUtf8', encodeUtf8)
import Gateway.Operation (Caller, callerNamed, entering)
import Network.HTTP.Types (HeaderName, RequestHeaders, hAuthorization, hContentType, status401)
import Network.Wai (Middleware, pathInfo, requestHeaders, responseLBS)
import Status (Born (..))

-- | The secret the proxy shares with the gateway.
newtype Token = Token ByteString

{- | A token, unless it is blank: a blank one would let in whoever sends none.
The blank around it is dropped: a secret read from a file ends in a newline
that no header can carry.
-}
token :: Text -> Maybe Token
token text
    | T.null secret = Nothing
    | otherwise = Just (Token (encodeUtf8 secret))
  where
    secret :: Text
    secret = T.strip text

{- | Let a request through to the API or to MCP only if it carries the token,
as @Authorization: Bearer@. Both are guarded together: they reach the same
operations, and a token that closed one and not the other would read as
protection and be none. Everything else, the health check first, stays open.
-}
bearerAuth :: Token -> Middleware
bearerAuth (Token expected) app req respond
    | not guarded || authorized = app req respond
    | otherwise = respond (responseLBS status401 [(hContentType, "application/json")] (encode unauthorized))
  where
    unauthorized :: Object
    unauthorized = errorFields UnauthorizedCode "This request carries no valid token. Send the shared token as 'Authorization: Bearer <token>'."
    guarded :: Bool
    guarded = take 1 (pathInfo req) `elem` [["api"], ["mcp"]]
    authorized :: Bool
    authorized = maybe False (sameBytes expected) (BS.stripPrefix "Bearer " =<< lookup hAuthorization (requestHeaders req))

-- | Whether two secrets are equal, in a time that depends on their length only and not on where they differ.
sameBytes :: ByteString -> ByteString -> Bool
sameBytes a b = BS.length a == BS.length b && foldl' (.|.) 0 (BS.zipWith xor a b) == 0

-- | The header in which the proxy names the REA agent that makes a request.
callerHeader :: HeaderName
callerHeader = "X-Bazalt-Agent"

{- | The agent that makes a request: none when the proxy names none. A header
that is not the identifier of an agent is said, not taken for none: the
request would be written down as nobody's.
-}
callerOf :: RequestHeaders -> Either Text (Maybe Caller)
callerOf hdrs = case (lookup callerHeader hdrs, lookup statusHeader hdrs) of
    (agent, Nothing) -> traverse named agent
    (Just agent, Just status) -> fmap Just (entering <$> marked status <*> named agent)
    (Nothing, Just _) -> Left "The header X-Bazalt-Status is given without X-Bazalt-Agent. What is proposed is proposed by an agent: the proxy must name it."
  where
    marked :: ByteString -> Either Text Born
    marked = \case
        "proposed" -> Right Proposed
        "auto" -> Right Auto
        _ -> Left "The header X-Bazalt-Status is neither \"proposed\" nor \"auto\". The proxy in front of the gateway must put one of the two there, or leave the header out."
    named :: ByteString -> Either Text Caller
    named = maybe (Left unreadable) Right . (callerNamed <=< either (const Nothing) Just . decodeUtf8')
    unreadable :: Text
    unreadable = "The header X-Bazalt-Agent does not hold the identifier of an agent. The proxy in front of the gateway must put there the identifier of the agent that makes the request, or leave the header out."

{- | The header in which the proxy says that what the agent enters is only
proposed, or counts without waiting for a person (ADR 0035).
-}
statusHeader :: HeaderName
statusHeader = "X-Bazalt-Status"

-- | The kinds of refusal over HTTP, each under its own status.
data ErrorCode = InvalidInputCode | NotFoundCode | RefusedCode | UnauthorizedCode
    deriving (Bounded, Enum)

-- | The code as a program reads it in the body.
codeText :: ErrorCode -> Text
codeText code = case code of
    InvalidInputCode -> "invalid_input"
    NotFoundCode -> "not_found"
    RefusedCode -> "refused"
    UnauthorizedCode -> "unauthorized"

-- | What the body of every refusal over HTTP holds: a code a program can test and a sentence a caller can read.
errorFields :: ErrorCode -> Text -> Object
errorFields code message = KM.singleton "error" (object ["code" .= codeText code, "message" .= message])
