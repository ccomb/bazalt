{-# LANGUAGE LambdaCase #-}

module ServerSpec (spec) where

import Control.Concurrent (forkIO, killThread, threadDelay)
import Control.Exception (IOException, bracket, try)
import Data.Aeson qualified as JSON
import Data.Set qualified as Set
import Data.Text qualified as T
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Message (Message (..), messageId, payload, setCreator, setFlow)
import MessageFlow (MessageFlow (..))
import MessageId (MessageId)
import Metadata (Metadata (..))
import Network.Socket (close, socketPort)
import Network.WebSockets qualified as WS
import Payload (Connection (..), Payload (..), Role (..), announced, kindOf)
import Server (Options (..), Port, serve)
import Service (Service (..))
import System.FilePath ((</>))
import System.IO.Temp (withSystemTempDirectory)
import System.Timeout (timeout)
import Test.Hspec (Spec, describe, expectationFailure, it, shouldBe)

spec :: Spec
spec = describe "The store, over its sockets" $
    it "routes by announced role, relays a refusal, echoes nothing and gives the history back" $
        withStore $ \port ->
            within $ client port $ \screen -> client port $ \gateway -> client port $ \capability -> do
                -- Everyone says what it is. The journal is empty: nothing comes back.
                announce screen 101 Front Interface >>= (`shouldBe` [])
                announce gateway 102 Gateway Interface >>= (`shouldBe` [])
                announce capability 103 Rules agentsAndResources >>= (`shouldBe` [])

                -- A request the capability accepts.
                send screen agentGone
                next capability >>= (`shouldBe` (number 1, Requested))
                send capability (answer Processed agentGone)
                next screen >>= (`shouldBe` (number 1, Processed))

                -- A request it refuses: the refusal comes back with its reason.
                send screen resourceGone
                next capability >>= (`shouldBe` (number 2, Requested))
                send capability (answer refused resourceGone)
                next screen >>= (`shouldBe` (number 2, refused))

                -- A request nobody handles, then one from the other interface.
                send screen eventGone
                mapM (const (next gateway)) everything >>= (`shouldBe` everything)
                send gateway otherAgentGone

                -- What comes next proves what did not come before: the screen never
                -- got its own requests back, the capability never got an answer nor
                -- the request of a kind it does not handle.
                next screen >>= (`shouldBe` (number 4, Requested))
                next capability >>= (`shouldBe` (number 4, Requested))

                -- A screen that comes back with nothing gets the whole history, in order.
                client port $ \again ->
                    announce again 104 Front Interface >>= (`shouldBe` everything <> [(number 4, Requested)])
  where
    agentsAndResources = Processor (Set.fromList (kindOf . load <$> [agentGone, resourceGone]))
    agentGone = request Front 1 (RemovedAgent (number 1))
    resourceGone = request Front 2 (RemovedResource (number 2))
    eventGone = request Front 3 (RemovedEvent (number 3))
    otherAgentGone = request Gateway 4 (RemovedAgent (number 4))
    refused = Error (T.pack "refused: this resource is still in stock")
    answer flow = setFlow flow . setCreator Rules
    -- what the gateway sees of the screen's work, in the order the store took it in
    everything = [(number 1, Requested), (number 1, Processed), (number 2, Requested), (number 2, refused), (number 3, Requested)]

-- | Run the store on a free port, with a journal that lives as long as the test.
withStore :: (Port -> IO a) -> IO a
withStore test = withSystemTempDirectory "store" $ \dir -> do
    port <- bracket (WS.makeListenSocket "127.0.0.1" 0) close (fmap fromIntegral . socketPort)
    bracket (forkIO (serve (Options (dir </> "messagestore.txt") "127.0.0.1" port))) killThread $ \_ ->
        awaitStore (100 :: Int) port >> test port
  where
    awaitStore attempts port =
        try (WS.runClient "127.0.0.1" port "/" (const (pure ()))) >>= \case
            Right () -> pure ()
            Left (err :: IOException)
                | attempts > 0 -> threadDelay 20000 >> awaitStore (attempts - 1) port
                | otherwise -> expectationFailure ("the store did not start: " <> show err)

-- | A test that waits for a message that never comes fails, it does not hang.
within :: IO () -> IO ()
within test = timeout 20000000 test >>= maybe (expectationFailure "a message was expected and never came") pure

client :: Port -> (WS.Connection -> IO a) -> IO a
client port = WS.runClient "127.0.0.1" port "/"

send :: WS.Connection -> Message -> IO ()
send conn = WS.sendTextData conn . JSON.encode

receive :: WS.Connection -> IO Message
receive conn = WS.receiveData conn >>= either fail pure . JSON.eitherDecode

-- | The next message, by what identifies it.
next :: WS.Connection -> IO MessageId
next = fmap messageId . receive

{- | Announce a connection that holds nothing, and collect what the store
sends back until it says the sync is over.
-}
announce :: WS.Connection -> Int -> Service -> Role -> IO [MessageId]
announce conn n service r = send conn (request service n (InitiatedConnection holdingNothing)) >> collect []
  where
    holdingNothing = Connection{lastMessageTime = 0, uuids = Set.empty, role = r}
    collect history = do
        msg <- receive conn
        case announced (payload msg) of
            Nothing -> collect (messageId msg : history)
            Just connection -> do
                (messageId msg, connection) `shouldBe` ((number n, Processed), holdingNothing)
                pure (reverse history)

request :: Service -> Int -> Payload -> Message
request service n = Message Metadata{uuid = number n, when = 0, from = [service], flow = Requested, author = Nothing, status = Nothing}

number :: Int -> UUID
number = UUID.fromWords 0 0 0 . fromIntegral
