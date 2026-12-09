{-# LANGUAGE OverloadedStrings #-}

{- | The gateway as one WAI application: the MCP endpoint and the HTTP API
over the same registry and the same engine, behind the shared token.
-}
module Gateway.App (
    Config (..),
    application,
) where

import Gateway.Auth (Token, bearerAuth)
import Gateway.Engine (Engine)
import Gateway.Http (httpApp)
import Gateway.Mcp (mcpApp)
import Gateway.Operation (Registry, Server)
import Network.Wai (Application, pathInfo)

-- | What a gateway is started with.
data Config = Config
    { sharedToken :: Token
    -- ^ The secret the proxy in front of the gateway sends with every request.
    , server :: Server
    }

-- | Serve a registry on an engine: MCP at @\/mcp@, the API under @\/api\/v1@, and @\/health@.
application :: Config -> Registry s -> Engine s -> Application
application config registry engine = bearerAuth (sharedToken config) $ \req ->
    case pathInfo req of
        ["mcp"] -> mcpApp (server config) registry engine req
        _ -> httpApp (server config) registry engine req
