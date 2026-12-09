{-# LANGUAGE OverloadedStrings #-}

import Control.Concurrent (MVar, modifyMVar_, newMVar, readMVar, threadDelay)
import Control.Exception (AsyncException (..), Handler (..), SomeException (..), catches)
import Control.Monad qualified as Monad (forever, unless)
import Data.Aeson qualified as JSON (eitherDecode, encode)
import Data.Map.Strict as Map (empty)
import Data.Map.Strict qualified as Map
import Data.Maybe qualified as Maybe
import Data.Set as Set (Set, empty, insert, member)
import Data.Text qualified as T
import Data.Time.Clock.POSIX (POSIXTime, getPOSIXTime)
import Data.Traversable (mapAccumL)
import Data.UUID.V4 qualified as UUID (nextRandom)
import Ident.Fragment (Fragment (..))
import Ident.Kinds (identifierKinds)
import Message (Message (Message), Pending, appendMessage, getFlow, getFragments, loadJournal, messageId, oldestFirst, payload, setCreator, setFlow, setFragments, trackPending)
import MessageFlow (MessageFlow (..))
import MessageId (MessageId)
import Metadata (Metadata (..))
import Network.WebSockets (ConnectionException (..))
import Network.WebSockets qualified as WS (ClientApp, Connection, receiveData, runClient, sendTextData)
import Options.Applicative qualified as Options
import Payload (Connection (..), Payload (..), Role (Processor), announced, kindOf)
import Service (Service (..))
import System.Exit (exitSuccess)

-- dir, port, file
data Options = Options !FilePath !Host !Port

type Host = String
type Port = Int

data State = State
    { lastNumbers :: Map.Map T.Text Int -- last identification number for each fragment name
    , pending :: Pending
    , uuids :: Set MessageId
    }
    deriving (Show)
type StateMV = MVar State

myself :: Service
myself = Ident

emptyState :: State
emptyState =
    State
        { lastNumbers = Map.empty
        , pending = Map.empty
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
            (Metadata{uuid = newUuid, Metadata.when = currentTime, Metadata.from = [myself], Metadata.flow = Requested, author = Nothing})
            (InitiatedConnection (Connection{lastMessageTime = 0, Payload.uuids = Main.uuids state, role = Processor identifierKinds}))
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
    answerPending = mapM_ answer . filter ((`Set.member` identifierKinds) . kindOf . payload) . oldestFirst . pending =<< readMVar stateMV
    answer request = do
        reply <- (`process` request) . lastNumbers <$> readMVar stateMV
        send conn reply
        putStrLn $ "Sent back this msg to the store: " ++ show reply
        record reply
    record msg = appendMessage msgPath msg >> modifyMVar_ stateMV (pure . (`update` msg))
    undecodable err = putStrLn $ "### ERROR ### decoding incoming message:\n" ++ err

{- | Take a message in. The numbers already given are read here, from the
answers, and nowhere else: they are the same after a restart or a sync.
-}
update :: State -> Message -> State
update state msg =
    state
        { lastNumbers = case getFlow msg of
            Processed -> foldl' given (lastNumbers state) (getFragments msg)
            Requested -> lastNumbers state
            Error _ -> lastNumbers state
        , pending = trackPending msg (pending state)
        , Main.uuids = Set.insert (messageId msg) (Main.uuids state)
        }

{- | Answer a request: give its next number to each sequence of the
identifier it carries, if it carries one, and mark it processed.
-}
process :: Map.Map T.Text Int -> Message -> Message
process numbers msg = setFlow Processed . setCreator myself $ setFragments numbered msg
  where
    numbered = snd $ mapAccumL number numbers (getFragments msg)

-- | Give a sequence its next number. Every other fragment is kept as it is.
number :: Map.Map T.Text Int -> Fragment -> (Map.Map T.Text Int, Fragment)
number numbers fragment = case fragment of
    Sequence name padding step start _ ->
        let next = step + Maybe.fromMaybe start (Map.lookup name numbers)
         in (Map.insert name next numbers, Sequence name padding step start (Just next))
    Free _ -> kept
    Fixed _ -> kept
    Existing _ _ -> kept
    YYYY _ -> kept
    YY _ -> kept
    MMMM _ -> kept
    MM _ -> kept
    Weekday _ -> kept
    DoM _ -> kept
    Hour _ -> kept
    Minute _ -> kept
    Second _ -> kept
    DateFrom _ _ -> kept
  where
    kept = (numbers, fragment)

-- | Remember the number an answer gave to a sequence. No other fragment carries one.
given :: Map.Map T.Text Int -> Fragment -> Map.Map T.Text Int
given numbers fragment = case fragment of
    Sequence name _ _ _ (Just n) -> Map.insert name n numbers
    Sequence _ _ _ _ Nothing -> numbers
    Free _ -> numbers
    Fixed _ -> numbers
    Existing _ _ -> numbers
    YYYY _ -> numbers
    YY _ -> numbers
    MMMM _ -> numbers
    MM _ -> numbers
    Weekday _ -> numbers
    DoM _ -> numbers
    Hour _ -> numbers
    Minute _ -> numbers
    Second _ -> numbers
    DateFrom _ _ -> numbers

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
                _ -> return ()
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
    let state = foldl update emptyState msgs -- TODO foldr or strict foldl ?
    putStrLn $ "STATE:\n" ++ show state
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
                <> Options.progDesc "Ident handles the identification needs"
                <> Options.header "Bazalt Ident"
            )
