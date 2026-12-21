{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The engine behind the store: the gateway as one of its interfaces.

The gateway holds no journal of its own. It asks the store for every message
when it connects, folds them into its state, and keeps folding what the store
sends afterwards. A command is sent as requests, one message at a time, and
each waits for the answer a capability gives it.
-}
module Gateway.Store (
    -- * The link to the store
    Store (..),
    Link,
    newLink,
    stayConnected,
    waitForSync,
    storeEngine,

    -- * What the gateway holds of the journal
    World (..),
    emptyWorld,
    takeIn,
) where

import Control.Concurrent (MVar, modifyMVar_, newMVar, threadDelay, withMVar)
import Control.Concurrent.STM (TVar, atomically, check, modifyTVar', newTVarIO, readTVar, readTVarIO, retry)
import Control.Exception (SomeAsyncException (..), SomeException, bracket_, fromException, throwIO, try)
import Control.Monad (forever)
import Data.Aeson qualified as JSON
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe)
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Clock.POSIX (getPOSIXTime)
import Data.Traversable (mapAccumM)
import Data.UUID (UUID)
import Data.UUID.V4 (nextRandom)
import Gateway.Engine (Engine (..))
import Gateway.Operation (Context (..), Outcome (..), callerEnters, callerId, derivedUuid)
import Message (Message (Message), Pending, getFlow, messageId, metadata, oldestFirst, payload, setFlow, trackPending)
import MessageFlow qualified as Flow
import MessageId (MessageId)
import Metadata (Metadata (..))
import Network.WebSockets qualified as WS
import Payload (Connection (..), Payload (InitiatedConnection), Role (Interface), announced)
import Service (Service (Gateway))
import System.IO (hPutStrLn, stderr)
import System.Timeout (timeout)

-- | Where the store listens, and how long a request waits for its answer.
data Store = Store
    { host :: String
    , port :: Int
    , patience :: Int
    -- ^ In microseconds. Past it, a message is reported as still pending.
    }

-- | What the gateway holds of the journal, folded into an @s@.
data World s = World
    { state :: !s
    , known :: !(Set MessageId)
    , answers :: !(Map UUID Outcome)
    -- ^ What became of each request that has an answer.
    , pending :: !Pending
    -- ^ The requests still without an answer: sent again at each connection.
    , synced :: !Bool
    -- ^ Whether the store has sent its whole journal at least once.
    }

emptyWorld :: s -> World s
emptyWorld start = World{state = start, known = Set.empty, answers = Map.empty, pending = Map.empty, synced = False}

{- | Take a message in. One the gateway already holds changes nothing; the
first answer to a request is the one that counts.
-}
takeIn :: (Message -> s -> s) -> Message -> World s -> World s
takeIn step msg world
    | messageId msg `Set.member` known world = world
    | otherwise =
        world
            { state = step msg (state world)
            , known = Set.insert (messageId msg) (known world)
            , answers = maybe id (Map.insertWith (\_ first -> first) (uuid (metadata msg))) (outcomeOf (getFlow msg)) (answers world)
            , pending = trackPending msg (pending world)
            }
  where
    outcomeOf flow = case flow of
        Flow.Requested -> Nothing
        Flow.Processed -> Just Processed
        Flow.Error why -> Just (Refused why)

-- | The gateway's side of its connection to the store.
data Link s = Link
    { world :: TVar (World s)
    , wire :: MVar (Maybe WS.Connection)
    -- ^ The open connection, if any. Holding it is what puts writes in order.
    , step :: Message -> s -> s
    , turn :: MVar ()
    -- ^ Held by the command that is deciding and sending: one at a time.
    }

-- | A link not connected yet, from the fold of one message and the state before any.
newLink :: (Message -> s -> s) -> s -> IO (Link s)
newLink fold start = Link <$> newTVarIO (emptyWorld start) <*> newMVar Nothing <*> pure fold <*> newMVar ()

-- | Return once the store has sent its whole journal.
waitForSync :: Link s -> IO ()
waitForSync link = atomically (readTVar (world link) >>= check . synced)

{- | Stay connected to the store for ever, connecting again one second after
each loss.
-}
stayConnected :: Store -> Link s -> IO a
stayConnected store link = forever $ do
    attempt (WS.runClient (host store) (port store) "/" (connected link)) >>= either (hPutStrLn stderr . ("The link to the store is down: " <>) . show) pure
    threadDelay 1000000

-- | Run an action and give back what stopped it, unless it was stopped from outside.
attempt :: IO a -> IO (Either SomeException a)
attempt action =
    try action >>= \case
        Left problem | Just (SomeAsyncException _) <- fromException problem -> throwIO problem
        outcome -> pure outcome

{- | One connection: say what the gateway holds, send again what has no
answer, then take in whatever the store sends.
-}
connected :: Link s -> WS.ClientApp ()
connected link conn = bracket_ plug unplug . forever $ WS.receiveData conn >>= either undecodable receive . JSON.eitherDecode
  where
    plug = modifyMVar_ (wire link) $ \_ -> do
        held <- readTVarIO (world link)
        hello <- handshake (known held)
        -- what has no answer yet is sent again in the order it was asked
        mapM_ (send conn) (hello : oldestFirst (pending held))
        pure (Just conn)
    unplug = modifyMVar_ (wire link) (const (pure Nothing))
    receive msg = atomically . modifyTVar' (world link) $ case announced (payload msg) of
        Just _ -> \held -> held{synced = True}
        Nothing -> takeIn (step link) msg
    undecodable why = hPutStrLn stderr ("A message of the store cannot be read: " <> why)

handshake :: Set MessageId -> IO Message
handshake held = do
    fresh <- nextRandom
    now <- getPOSIXTime
    pure $
        Message
            Metadata{uuid = fresh, when = now, from = [Gateway], flow = Flow.Requested, author = Nothing, status = Nothing}
            (InitiatedConnection Connection{lastMessageTime = 0, uuids = held, role = Interface})

send :: WS.Connection -> Message -> IO ()
send conn = WS.sendTextData conn . JSON.encode

-- | How the messages of a command are being sent.
data Course
    = -- | each after the answer to the one before
      Waiting
    | -- | one had no answer in time: the rest follows it without waiting
      Following
    | -- | one was refused: nothing more is sent
      Stopped

{- | The engine of a link. The messages of a command are sent in order, each
after the answer to the one before, and nothing is sent after one that was
refused: a command is not left half written knowingly. After one that has no
answer in time, the rest is sent at once: the store then holds the whole
command in its order, to be answered when a capability comes back.
-}
storeEngine :: Store -> (Context -> s -> Payload -> Either Text s) -> Link s -> Engine s
storeEngine store rules link =
    Engine
        { accepts = rules
        , readState = state <$> readTVarIO (world link)
        , deciding = \decide -> withMVar (turn link) (const (readTVarIO (world link) >>= decide . expected))
        , submit = \context -> fmap snd . mapAccumM (hand context) (0, Waiting)
        }
  where
    -- The state once every request still without an answer is processed.
    expected held = foldl' (\s request -> step link (setFlow Flow.Processed request) s) (state held) (oldestFirst (pending held))

    hand :: Context -> (Int, Course) -> Payload -> IO ((Int, Course), Outcome)
    hand context (position, course) fact = case course of
        Waiting -> next <$> deliver (timeout (patience store) . answerTo) request
        Following -> next <$> deliver (fmap Just . answerSoFar) request
        Stopped -> pure ((position + 1, Stopped), Refused "Not sent: an earlier fact of this request was refused.")
      where
        request = requestFor context position fact
        next outcome = ((position + 1, after outcome), outcome)
        after outcome = case (outcome, course) of
            (Processed, _) -> course
            (Pending, _) -> Following
            (Refused _, _) -> Stopped

    -- Send a request, then give its answer as the given way of waiting finds it.
    deliver :: (UUID -> IO (Maybe Outcome)) -> Message -> IO Outcome
    deliver await msg = do
        sent <- withMVar (wire link) $ \case
            Nothing -> pure False
            Just conn -> do
                atomically (modifyTVar' (world link) (takeIn (step link) msg))
                -- A connection that fails here is noticed by its reader: the
                -- request stays pending and is sent again at the next one.
                True <$ attempt (send conn msg)
        if sent
            then fromMaybe Pending <$> await (uuid (metadata msg))
            else pure (Refused "The store cannot be reached, so this fact was not sent. Try again later.")

    answerTo :: UUID -> IO Outcome
    answerTo asked = atomically (readTVar (world link) >>= maybe retry pure . Map.lookup asked . answers)

    answerSoFar :: UUID -> IO Outcome
    answerSoFar asked = fromMaybe Pending . Map.lookup asked . answers <$> readTVarIO (world link)

{- | The request that carries one message of a command: its identifier
follows from the command's own, and its author is who made the request. Each
is dated one microsecond after the one before: wherever requests are sorted
by time, the order of the command survives.
-}
requestFor :: Context -> Int -> Payload -> Message
requestFor context position =
    Message
        Metadata
            { uuid = derivedUuid context ("message " <> T.pack (show position))
            , when = arrivedAt context + fromIntegral position / 1000000
            , from = [Gateway]
            , flow = Flow.Requested
            , author = callerId <$> caller context
            , status = callerEnters =<< caller context
            }
