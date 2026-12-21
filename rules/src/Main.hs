{-# LANGUAGE OverloadedStrings #-}

import Control.Concurrent (MVar, modifyMVar_, newMVar, readMVar, threadDelay)
import Control.Exception (AsyncException (..), Handler (..), SomeException (..), catches)
import Control.Monad qualified as Monad (forever, unless)
import Data.Aeson qualified as JSON (eitherDecode, encode)
import Data.Set as Set (Set, difference, empty, insert, member)
import Data.Time.Clock.POSIX (POSIXTime, getPOSIXTime)
import Data.UUID.V4 qualified as UUID (nextRandom)
import Ident.Kinds (identifierKinds)
import Message (Message (Message), appendMessage, getFlow, loadJournal, messageId, metadata, payload, setCreator, setFlow)
import MessageFlow (MessageFlow (..))
import MessageId (MessageId)
import Metadata (Metadata (..))
import Network.WebSockets (ConnectionException (..))
import Network.WebSockets qualified as WS (ClientApp, Connection, receiveData, runClient, sendTextData)
import Options.Applicative qualified as Options
import Payload (Connection (..), Payload (..), PayloadKind, Role (Processor), announced, factKinds, kindOf)
import Rea.Rules (checkMessage, describe)
import Rea.State qualified as Rea
import Service (Service (..))
import System.Exit (die, exitSuccess)

-- dir, port, file
data Options = Options !FilePath !Host !Port

type Host = String

type Port = Int

data State = State
    { facts :: !Rea.State
    -- ^ What the accepted facts say: a request is checked against it.
    , waiting :: ![Message]
    -- ^ The requests not answered yet, in the order the store sent them.
    , uuids :: !(Set MessageId)
    }

type StateMV = MVar State

myself :: Service
myself = Rules

-- | Every kind of fact that `ident` does not handle: the kinds of `dumb`, whose place this service takes.
handled :: Set PayloadKind
handled = factKinds `Set.difference` identifierKinds

emptyState :: State
emptyState =
    State
        { facts = Rea.empty
        , waiting = []
        , Main.uuids = Set.empty
        }

options :: Options.Parser Options
options =
    Options
        <$> Options.strOption
            ( Options.short 'f'
                <> Options.long "file"
                <> Options.value "data/messagestore.txt"
                <> Options.help "Filename of the file containing messages"
            )
        <*> Options.strOption
            ( Options.short 'h'
                <> Options.long "store_host"
                <> Options.value "localhost"
                <> Options.help "Hostname of the Store service. [default: localhost]"
            )
        <*> Options.option
            Options.auto
            ( Options.long "store_port"
                <> Options.metavar "STORE_PORT"
                <> Options.value 8081
                <> Options.help "Port of the Store service.  [default: 8081]"
            )

send :: WS.Connection -> Message -> IO ()
send conn = WS.sendTextData conn . JSON.encode

-- | Stay connected to the store: keep what it sends, and answer its requests.
clientApp :: FilePath -> StateMV -> WS.ClientApp ()
clientApp msgPath stateMV conn = do
    putStrLn "Connected!"
    newUuid <- UUID.nextRandom
    currentTime <- getPOSIXTime
    state <- readMVar stateMV
    send conn $
        Message
            (Metadata{uuid = newUuid, Metadata.when = currentTime, Metadata.from = [myself], Metadata.flow = Requested, author = Nothing, status = Nothing})
            (InitiatedConnection (Connection{lastMessageTime = 0, Payload.uuids = Main.uuids state, role = Processor handled}))
    -- The store first sends what this service lacks, each past request before
    -- its answer: nothing is answered until all of it is there.
    untilSynced
    Monad.forever $ answerPending >> takeNext
  where
    untilSynced = takeNext >>= (`Monad.unless` untilSynced)
    -- Keep the next message of the store. True when it ends the sync.
    takeNext = WS.receiveData conn >>= either ((False <$) . undecodable) takeIn . JSON.eitherDecode
    takeIn msg = case announced (payload msg) of
        Just _ -> True <$ putStrLn "Finished syncing from Store"
        Nothing -> do
            known <- Set.member (messageId msg) . Main.uuids <$> readMVar stateMV
            False <$ Monad.unless known (record msg)
    -- A journal written before roles existed can hold a request of another kind.
    answerPending = mapM_ answer . filter ((`Set.member` handled) . kindOf . payload) . waiting =<< readMVar stateMV
    -- Each answer is recorded before the next request is read: an accepted
    -- fact is part of what the next one is checked against.
    answer request = do
        reply <- (`process` request) . facts <$> readMVar stateMV
        send conn reply
        putStrLn $ "Sent back this msg to the store: " ++ show reply
        record reply
    record msg = appendMessage msgPath msg >> modifyMVar_ stateMV (pure . (`update` msg))
    undecodable err = putStrLn $ "### ERROR ### decoding incoming message:\n" ++ err

{- | Take a message in: an accepted fact enters the REA state, a request
waits for its answer.
-}
update :: State -> Message -> State
update state msg =
    state
        { facts = Rea.record msg (facts state)
        , waiting = queue msg (waiting state)
        , Main.uuids = Set.insert (messageId msg) (Main.uuids state)
        }

{- | A request waits behind the earlier ones until its answer arrives. The
order is the one of the store's journal, not the time each message carries:
a fact is checked against those the store received before it (ADR 0018),
and the clocks of two interfaces do not say which of their facts came first.
-}
queue :: Message -> [Message] -> [Message]
queue msg = case getFlow msg of
    Requested -> (<> [msg])
    Processed -> answered
    Error _ -> answered
  where
    answered = filter ((/= uuid (metadata msg)) . uuid . metadata)

-- | Answer a request: accept its fact, or refuse it and say why.
process :: Rea.State -> Message -> Message
process journal request = setFlow answer (setCreator myself request)
  where
    answer = either (Error . describe) (const Processed) (checkMessage journal request)

maxWait :: Int
maxWait = 10

reconnectClient :: Int -> POSIXTime -> Host -> Port -> FilePath -> StateMV -> IO ()
reconnectClient waitTime previousTime host port msgPath stateMV = do
    putStrLn $ "Waiting " ++ show waitTime ++ " seconds"
    threadDelay $ waitTime * 1000000
    putStrLn $ "Connecting to Store at ws://" ++ host ++ ":" ++ show port ++ "..."

    catches
        (WS.runClient host port "/" (clientApp msgPath stateMV))
        [ Handler
            (\(_ :: ConnectionException) -> reconnectClient 1 previousTime host port msgPath stateMV)
        , Handler
            ( \(e :: AsyncException) -> case e of
                UserInterrupt -> do
                    putStrLn "Stopping..."
                    exitSuccess
                ThreadKilled -> die "Stopped: the thread of the connection was killed."
                StackOverflow -> die "Stopped: the stack overflowed."
                HeapOverflow -> die "Stopped: the heap overflowed."
            )
        , Handler
            ( \(_ :: SomeException) ->
                do
                    disconnectTime <- getPOSIXTime
                    let newWaitTime = if fromEnum (disconnectTime - previousTime) >= (1000000000000 * (maxWait + 1)) then 1 else min maxWait $ waitTime + 1
                    reconnectClient newWaitTime disconnectTime host port msgPath stateMV
            )
        ]

serve :: Options -> IO ()
serve (Options msgPath storeHost storePort) = do
    firstTime <- getPOSIXTime
    -- Reconstruct the state
    putStrLn "Reconstructing the State..."
    msgs <- loadJournal msgPath
    let state = foldl' update emptyState msgs
    putStrLn $ "Replayed " ++ show (length msgs) ++ " messages, " ++ show (length (waiting state)) ++ " of them requests still waiting"
    -- keep connection to the Store
    reconnectClient 1 firstTime storeHost storePort msgPath =<< newMVar state

main :: IO ()
main =
    serve =<< Options.execParser opts
  where
    opts =
        Options.info
            (options Options.<**> Options.helper)
            ( Options.fullDesc
                <> Options.progDesc "Rules checks each fact against the journal, and answers Processed or Error with the reason"
                <> Options.header "Bazalt Rules"
            )
