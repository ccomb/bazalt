{- | The store over WebSockets: the effects around the rules of "Routing".
It keeps the journal, and passes each new message on to the connections its
rules name.
-}
module Server (Options (..), Host, Port, serve) where

import Control.Concurrent (Chan, MVar, forkIO, killThread, modifyMVar_, newChan, newMVar, readChan, writeChan, writeList2Chan)
import Control.Exception (bracket, finally)
import Control.Monad (forever)
import Data.Aeson qualified as JSON
import Data.Foldable (for_)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.Unique (Unique, newUnique)
import Message (Message, addVisited, appendMessage, creator, endOfSync, loadJournal, messageId, payload)
import Network.WebSockets qualified as WS
import Payload (Connection (..), Role, announced)
import Routing (State (..), emptyState, recipients, syncBack, update)
import Service (Service (Store))

-- | The journal file, then the host and the port to listen on.
data Options = Options FilePath Host Port

type Host = String

type Port = Int

-- | A connection that has announced itself.
data Client = Client
    { service :: Maybe Service
    -- ^ who it says it is: shown in the log, never used to route
    , announcedRole :: Role
    , outbox :: Chan Message
    -- ^ what is waiting to be written to its socket, in order
    }

-- | What the store holds while it runs.
data Hub = Hub
    { state :: State
    , clients :: Map Unique Client
    }

myself :: Service
myself = Store

{- | Serve one connection. Everything it brings is handled under one lock:
a message is checked, written, recorded and queued for its recipients in one
step, and a connection that announces itself is registered in the same step
as its history is queued, so that it misses nothing and nothing overtakes
its history.
-}
serverApp :: FilePath -> MVar Hub -> WS.ServerApp
serverApp journalPath hubMV pendingConn = do
    conn <- WS.acceptRequest pendingConn
    me <- newUnique
    mine <- newChan
    let deliver = forever $ readChan mine >>= WS.sendTextData conn . JSON.encode
        leave = modifyMVar_ hubMV $ \hub -> pure hub{clients = Map.delete me (clients hub)}
        takeIn msg = modifyMVar_ hubMV $ \hub -> case announced (payload msg) of
            Just connection -> do
                let history = syncBack connection (state hub)
                writeList2Chan mine $ (addVisited myself <$> history) <> [endOfSync myself msg connection]
                putStrLn $ "Connected: " <> show (creator msg) <> " as " <> show (role connection) <> ", lacking " <> show (length history) <> " messages"
                pure hub{clients = Map.insert me (Client (creator msg) (role connection) mine) (clients hub)}
            Nothing
                | messageId msg `Set.member` known (state hub) -> pure hub
                | otherwise -> do
                    appendMessage journalPath msg
                    let to = Map.restrictKeys (clients hub) $ recipients me (announcedRole <$> clients hub) msg
                    for_ to $ \client -> writeChan (outbox client) (addVisited myself msg)
                    putStrLn $ "Sent to " <> show (service <$> Map.elems to)
                    pure hub{state = update (state hub) msg}
    (bracket (forkIO deliver) killThread . const . WS.withPingThread conn 30 (pure ()) . forever $ WS.receiveData conn >>= either undecodable takeIn . JSON.eitherDecode)
        `finally` leave
  where
    undecodable err = putStrLn $ "### ERROR ### decoding incoming message:\n" <> err

serve :: Options -> IO ()
serve (Options journalPath host port) = do
    putStrLn "Reconstructing the State..."
    rebuilt <- foldl' update emptyState <$> loadJournal journalPath
    putStrLn $ show (length (journal rebuilt)) <> " messages in the journal, " <> show (length (pending rebuilt)) <> " requests without an answer"
    hubMV <- newMVar Hub{state = rebuilt, clients = Map.empty}
    putStrLn $ "Bazalt Store, serving from " <> host <> ":" <> show port <> "/"
    WS.runServerWithOptions WS.defaultServerOptions{WS.serverHost = host, WS.serverPort = port} (serverApp journalPath hubMV)
