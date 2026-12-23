{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The service a client works in: it shows the tables of a journal, read
for one agent (@docs\/adr\/0034@), and passes on the answer of a person to
what an assistant entered (@docs\/adr\/0039@). It keeps no journal: it asks
the gateway, with the gateway's token, which never leaves this program.
-}
module Main (main) where

import Control.Exception (try)
import Data.Aeson (Value, encode, object, (.=))
import Data.ByteString.Char8 qualified as BC
import Data.ByteString.Lazy qualified as BL
import Data.String (fromString)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding (encodeUtf8)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Network.HTTP.Client qualified as Client
import Network.HTTP.Types (RequestHeaders, Status, hAuthorization, hContentType, queryToQueryText, status200, status400, status401, status403, status404, status502)
import Network.Wai qualified as Wai
import Network.Wai.Handler.Warp qualified as Warp
import Options.Applicative
import System.Environment (lookupEnv)
import System.Exit (die)
import Tables.Ask (Asked (..), Refused (..), answering, asked, operation, sentence, speaking)

data Options = Options
    { dir :: FilePath
    , host :: String
    , port :: Int
    , agent :: UUID
    , gatewayHost :: String
    , gatewayPort :: Int
    }

options :: Parser Options
options =
    Options
        <$> strOption (short 'd' <> long "dir" <> value "." <> help "Directory containing the index file and the static directory")
        <*> strOption (long "host" <> value "localhost" <> help "IP or hostname to listen to. Whoever reaches it reads every table of the agent, and answers as any agent it names: only the proxy may. [default: localhost]")
        <*> option auto (long "port" <> short 'p' <> metavar "PORT" <> value 8083 <> help "Port number to listen to. [default: 8083]")
        <*> option (maybeReader UUID.fromString) (long "agent" <> metavar "UUID" <> help "Identifier of the agent the tables are read for")
        <*> strOption (long "gateway_host" <> value "localhost" <> help "Hostname of the gateway. [default: localhost]")
        <*> option auto (long "gateway_port" <> metavar "GATEWAY_PORT" <> value 8082 <> help "Port of the gateway. [default: 8082]")

-- | How to reach the gateway: where it is, and the token every request carries.
data Gateway = Gateway Client.Manager Client.Request

{- | The gateway, waited for as long as it takes to write. It bounds the wait
for each fact itself, and giving up before it would report as a failure what
it goes on writing.
-}
patient :: Gateway -> Gateway
patient (Gateway manager base) = Gateway manager base{Client.responseTimeout = Client.responseTimeoutNone}

{- | Ask the gateway for one operation, for whom those headers name, and give
its status and its body as they are. A token the gateway refuses is the
service's own fault, not the reader's: the gateway's sentence about it is not
passed on.
-}
call :: Gateway -> RequestHeaders -> Text -> Value -> IO Wai.Response
call (Gateway manager base) speaker named input =
    either unreachable passedOn <$> try (Client.httpLbs request manager)
  where
    request =
        base
            { Client.method = "POST"
            , Client.path = "/api/v1/" <> encodeUtf8 named
            , Client.requestHeaders = Client.requestHeaders base <> speaker
            , Client.requestBody = Client.RequestBodyLBS (encode input)
            }
    passedOn response
        | Client.responseStatus response == status401 =
            refuse status502 "gateway_refused" "The gateway refuses the token of this service: nothing can be read or answered until it is started with the right one."
        | otherwise = json (Client.responseStatus response) (Client.responseBody response)
    -- the exception is not shown: it holds the request
    unreachable :: Client.HttpException -> Wai.Response
    unreachable _ = refuse status502 "gateway_unreachable" "The gateway cannot be reached: nothing can be read or answered until it runs."

json :: Status -> BL.ByteString -> Wai.Response
json status = Wai.responseLBS status [(hContentType, "application/json")]

-- | A refusal in the shape the gateway gives its own.
refuse :: Status -> Text -> Text -> Wai.Response
refuse status code message = json status (encode (object ["error" .= object ["code" .= code, "message" .= message]]))

app :: Options -> Gateway -> Wai.Application
app o gateway request respond =
    respond =<< case asked (Wai.requestMethod request) (Wai.pathInfo request) (queryToQueryText (Wai.queryString request)) (Wai.requestHeaders request) of
        -- shown inside the page of another site, it could have its reader answer without knowing it
        Right Page -> file "text/html" [("Content-Security-Policy", "frame-ancestors 'self'")] "/index.html"
        Right Script -> file "text/javascript" [] "/static/app.js"
        Right Style -> file "text/css; charset=utf-8" [] "/static/style.css"
        Right (Reading reading) -> uncurry (call gateway []) (operation o.agent reading)
        Right (MayAnswer may) -> pure (json status200 (encode (object ["may_answer" .= may])))
        Right (Answering person answer item) -> uncurry (call (patient gateway) (speaking person)) (answering answer item)
        Left refused -> pure $ case refused of
            NoSuchAddress -> refuse status404 "not_found" (sentence refused)
            NamesNoOne -> refuse status403 "forbidden" (sentence refused)
            NotAnIdentifier _ -> refuse status400 "invalid_input" (sentence refused)
            NotADay _ -> refuse status400 "invalid_input" (sentence refused)
  where
    file kind others path = pure (Wai.responseFile status200 ((hContentType, kind) : others) (o.dir <> path) Nothing)

nonBlank :: Text -> Maybe Text
nonBlank text = if T.null text then Nothing else Just text

main :: IO ()
main = do
    o <- execParser (info (options <**> helper) (fullDesc <> progDesc "Shows the tables of a journal, read for one agent" <> header "Bazalt tables"))
    -- read as the gateway reads it: the blank around it dropped, and a blank one refused
    secret <- maybe (die "BAZALT_GATEWAY_TOKEN must hold the token of the gateway.") (pure . encodeUtf8) . (nonBlank . T.strip . T.pack =<<) =<< lookupEnv "BAZALT_GATEWAY_TOKEN"
    manager <- Client.newManager Client.defaultManagerSettings
    let base =
            Client.defaultRequest
                { Client.host = BC.pack o.gatewayHost
                , Client.port = o.gatewayPort
                , Client.requestHeaders = [(hAuthorization, "Bearer " <> secret), (hContentType, "application/json")]
                }
    putStrLn ("Bazalt tables, read for the agent " <> UUID.toString o.agent <> ", serving on http://" <> o.host <> ":" <> show o.port <> "/")
    Warp.runSettings (Warp.setHost (fromString o.host) (Warp.setPort o.port Warp.defaultSettings)) (app o (Gateway manager base))
