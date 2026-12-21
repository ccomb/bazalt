{-# LANGUAGE OverloadedStrings #-}

import Control.Concurrent (Chan, MVar, dupChan, forkIO, killThread, modifyMVar_, newChan, newMVar, readChan, readMVar, threadDelay, writeChan)
import Control.Exception (Handler (..), SomeException (SomeException), bracket, catches)
import Control.Monad qualified as Monad (forever, unless)
import Data.Aeson qualified as JSON (eitherDecode, encode)
import Data.ByteString qualified as BS (append)
import Data.Function ((&))
import Data.Map.Strict as Map (empty)
import Data.Set as Set (Set, empty, insert, member, notMember)
import Data.Text qualified as T (Text, append, split, unpack)
import Data.Text.Encoding (decodeUtf8, encodeUtf8)
import Data.Time.Clock.POSIX
import Data.UUID.V4 qualified as UUID (nextRandom)
import Data.Unique (Unique, newUnique)
import Message (Message (..), Pending, addVisited, appendMessage, endOfSync, getFlow, loadJournal, messageId, oldestFirst, payload, trackPending)
import MessageFlow (MessageFlow (..))
import MessageId (MessageId)
import Metadata (Metadata (..))
import Network.HTTP.Types (status200)
import Network.Wai qualified as Wai
import Network.Wai.Handler.Warp qualified as Warp
import Network.Wai.Handler.WebSockets (websocketsOr)
import Network.WebSockets (ConnectionException (..))
import Network.WebSockets qualified as WS
import Options.Applicative
import Payload (Connection (..), Payload (..), Role (Interface), announced)
import Service (Service (..))

-- dir, port, file
data Options = Options !String !Host !Port !FilePath !Host !Port

type Host = String

type Port = Int

data State = State
    { pending :: Pending
    , uuids :: Set MessageId
    , journal :: [Message]
    -- ^ every message of the journal file, newest first
    }
    deriving (Show)

-- | Who handed a message to the studio: the store, or one of the browsers.
data Origin = FromStore | FromBrowser Unique
    deriving (Eq)

-- | What the threads of the studio share.
data Hub = Hub
    { journalPath :: FilePath
    , stateMV :: MVar State
    , bus :: Chan (Origin, Message)
    {- ^ every accepted message. Each browser reads a copy of the channel; the
    link to the store reads the channel itself, which keeps the messages while
    the store is away and lets go of them once they are forwarded.
    -}
    }

myself :: Service
myself = Studio

emptyState :: State
emptyState =
    State
        { pending = Map.empty
        , Main.uuids = Set.empty
        , journal = []
        }

options :: Parser Options
options =
    Options
        <$> strOption (short 'd' <> long "dir" <> value "." <> help "Directory containing the index file and static directory")
        <*> strOption (long "host" <> value "localhost" <> help "IP or Hostname to listen to. [default: localhost]")
        <*> option auto (long "port" <> short 'p' <> metavar "PORT" <> value 8080 <> help "Port number to listen to.  [default: 8080]")
        <*> strOption (short 'f' <> long "file" <> value "messagestore.txt" <> help "Filename of the file containing messages")
        <*> strOption (long "store_host" <> value "localhost" <> help "Hostname of the Store service. [default: localhost]")
        <*> option auto (long "store_port" <> metavar "STORE_PORT" <> value 8081 <> help "Port of the Store service.  [default: 8081]")

contentType :: T.Text -> T.Text
contentType filename = case reverse $ T.split (== '.') filename of
    "css" : _ -> "css"
    "js" : _ -> "javascript"
    _ -> "raw"

send :: WS.Connection -> Message -> IO ()
send conn = WS.sendTextData conn . JSON.encode

{- | Take in a message the studio has not seen yet: write it to the journal,
remember it, and hand it to the threads that pass it on. A message already
seen is dropped, so nothing is written or passed on twice.
-}
accept :: Hub -> Origin -> Message -> IO ()
accept hub origin msg = modifyMVar_ (stateMV hub) $ \state ->
    if messageId msg `Set.member` Main.uuids state
        then pure state
        else do
            appendMessage (journalPath hub) msg
            writeChan (bus hub) (origin, msg)
            pure $! update state msg

-- | Serve one browser: pass on to it what the others and the store bring, and take in what it sends.
serverApp :: Hub -> WS.ServerApp
serverApp hub pending_conn = do
    browserChan <- dupChan (bus hub)
    conn <- WS.acceptRequest pending_conn
    me <- newUnique
    putStrLn "New browser connected"
    let passOn = Monad.forever $ do
            (origin, msg) <- readChan browserChan
            Monad.unless (origin == FromBrowser me) $ send conn (addVisited myself msg)
        takeIn msg = case announced (payload msg) of
            Just connection -> do
                -- send back the messages the browser lacks, oldest first
                state <- readMVar (stateMV hub)
                let missing = reverse $ filter ((`Set.notMember` Payload.uuids connection) . messageId) (journal state)
                mapM_ (send conn . addVisited myself) missing
                putStrLn $ "Sent the " ++ show (length missing) ++ " missing messages to the browser"
                send conn (endOfSync myself msg connection)
            Nothing -> case getFlow msg of
                Requested -> accept hub (FromBrowser me) msg
                Processed -> answerFromBrowser
                Error _ -> answerFromBrowser
        answerFromBrowser = putStrLn "Ignored an answer coming from a browser: a browser only asks"
    bracket (forkIO passOn) killThread . const . WS.withPingThread conn 30 (return ()) . Monad.forever $
        WS.receiveData conn >>= either undecodable takeIn . JSON.eitherDecode

-- | Stay connected to the store: send it what the browsers bring, and take in what it sends.
clientApp :: Hub -> WS.ClientApp ()
clientApp hub conn = do
    putStrLn "Connected!"
    newUuid <- UUID.nextRandom
    currentTime <- getPOSIXTime
    state <- readMVar (stateMV hub)
    send conn $
        Message
            (Metadata{uuid = newUuid, Metadata.when = currentTime, from = [myself], flow = Requested, author = Nothing, status = Nothing})
            (InitiatedConnection (Connection{lastMessageTime = 0, Payload.uuids = Main.uuids state, role = Interface}))
    -- a request without its answer may never have reached the store: send them
    -- again, in the order they were made
    mapM_ (send conn . addVisited myself) (oldestFirst (pending state))
    let forward = Monad.forever $ do
            (origin, msg) <- readChan (bus hub)
            Monad.unless (origin == FromStore) $ send conn (addVisited myself msg)
        takeIn msg = case announced (payload msg) of
            Just _ -> putStrLn "Finished syncing from Store"
            Nothing -> accept hub FromStore msg
    bracket (forkIO forward) killThread . const . Monad.forever $
        WS.receiveData conn >>= either undecodable takeIn . JSON.eitherDecode

undecodable :: String -> IO ()
undecodable err = putStrLn $ "Error decoding incoming message:\n" ++ err

update :: State -> Message -> State
update state msg =
    state
        { pending = trackPending msg (pending state)
        , Main.uuids = Set.insert (messageId msg) (Main.uuids state)
        , journal = msg : journal state
        }

httpApp :: Options -> Wai.Application
httpApp (Options d _ _ _ _ _) request respond = do
    Wai.rawPathInfo request
        & decodeUtf8
        & T.append "Request "
        & T.unpack
        & putStrLn
    respond $ case Wai.pathInfo request of
        "static" : pathtail -> case pathtail of
            filename : _ ->
                let ct = BS.append "text/" (encodeUtf8 (contentType filename))
                 in Wai.responseFile status200 [("Content-Type", ct)] (d ++ "/static/" ++ T.unpack filename) Nothing
            _ -> Wai.responseLBS status200 [("Content-Type", "text/html")] ""
        "changelog" : _ -> Wai.responseFile status200 [("Content-Type", "text/html")] (d ++ "/static/changelog.html") Nothing
        _ -> Wai.responseFile status200 [("Content-Type", "text/html")] (d ++ "/index.html" :: String) Nothing

maxWait :: Int
maxWait = 10

reconnectClient :: Int -> POSIXTime -> Host -> Port -> Hub -> IO ()
reconnectClient waitTime previousTime host port hub = do
    putStrLn $ "Waiting " ++ show waitTime ++ " seconds"
    threadDelay $ waitTime * 1000000
    putStrLn $ "Connecting to Store at ws://" ++ host ++ ":" ++ show port ++ "..."
    catches
        (WS.runClient host port "/" (clientApp hub))
        [ Handler
            ( \(e :: ConnectionException) -> do
                print e
                reconnectClient 1 previousTime host port hub
            )
        , Handler
            ( \(SomeException e) -> do
                print e
                disconnectTime <- getPOSIXTime
                let newWaitTime = if fromEnum (disconnectTime - previousTime) >= (1000000000000 * (maxWait + 1)) then 1 else min maxWait $ waitTime + 1
                reconnectClient newWaitTime disconnectTime host port hub
            )
        ]

serve :: Options -> IO ()
serve (Options d host port msgPath storeHost storePort) = do
    putStrLn "Reconstructing the State..."
    msgs <- loadJournal msgPath
    let state = foldl update emptyState msgs -- TODO foldr or strict foldl ?
    putStrLn $ "Computed State:" ++ show state
    hub <- Hub msgPath <$> newMVar state <*> newChan
    -- keep connection to the Store
    firstTime <- getPOSIXTime
    _ <- forkIO $ reconnectClient 1 firstTime storeHost storePort hub
    putStrLn $! "Bazalt Studio, serving on http://" ++ show host ++ ":" ++ show port ++ "/"
    -- listen for client browsers
    Warp.run port $ websocketsOr WS.defaultConnectionOptions (serverApp hub) $ httpApp (Options d host port msgPath storeHost storePort)

main :: IO ()
main =
    serve =<< execParser opts
  where
    opts =
        info
            (options <**> helper)
            ( fullDesc
                <> progDesc "Studio helps you define your application domain"
                <> header "Bazalt Studio"
            )
