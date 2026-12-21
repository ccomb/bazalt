{-# LANGUAGE OverloadedStrings #-}

{- | The gateway behind the store, against a store the test plays: it gives
its journal to whoever connects, then does with each request what the test
says.
-}
module StoreSpec (spec) where

import Control.Concurrent (forkIO, killThread, threadDelay)
import Control.Exception (bracket, finally, handle)
import Control.Monad (forever, unless, void)
import Data.Aeson qualified as JSON
import Data.IORef (IORef, atomicModifyIORef', modifyIORef', newIORef, readIORef)
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.Text (Text)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Gateway.Engine (Engine (..), newContext)
import Gateway.Operation (Context, Outcome (..), callerNamed)
import Gateway.Store (Store (..), World (..), emptyWorld, newLink, stayConnected, storeEngine, takeIn, waitForSync)
import Message (Message (..), endOfSync, messageId, metadata, payload, setCreator, setFlow)
import MessageFlow qualified as Flow
import MessageId (MessageId)
import Metadata (Metadata (..))
import Network.Socket (accept, close, socketPort)
import Network.WebSockets qualified as WS
import Payload (Connection (..), Payload (RemovedAgent), announced)
import Service qualified
import System.Timeout (timeout)
import Test.Hspec hiding (pending)

spec :: Spec
spec = describe "the gateway behind the store" . around_ within $ do
    it "takes a message in once, and keeps the first answer to a request" $ do
        let world = foldr (takeIn hold) (emptyWorld []) [fact (Flow.Error "too late") 1, fact Flow.Processed 1, fact Flow.Requested 1, fact Flow.Requested 1]
        state world `shouldBe` map messageId [fact Flow.Requested 1, fact Flow.Processed 1, fact (Flow.Error "too late") 1]
        (Map.toList (answers world), null (pending world)) `shouldBe` ([(number 1, Processed)], True)

    it "holds what the store holds as soon as it is connected" $
        withStore [fact Flow.Requested 1, fact Flow.Processed 1] (const (Answers Flow.Processed)) $ \port _ ->
            withGateway port $ \engine ->
                readState engine `shouldReturn` map messageId [fact Flow.Requested 1, fact Flow.Processed 1]

    it "sends the facts of a request one after the other, as written by who asked, and holds each once it is answered" $
        withStore [] (const (Answers Flow.Processed)) $ \port asked ->
            withGateway port $ \engine -> do
                outcomes <- submit engine `flip` map (RemovedAgent . number) [1, 2] =<< bySeven
                sent <- asked
                outcomes `shouldBe` [Processed, Processed]
                map payload sent `shouldBe` map (RemovedAgent . number) [1, 2]
                map ((\m -> (author m, from m, flow m)) . metadata) sent `shouldBe` replicate 2 (Just (number 7), [Service.Gateway], Flow.Requested)
                readState engine `shouldReturn` concat [messageId <$> [m, setFlow Flow.Processed m] | m <- sent]

    it "sends nothing after a fact the store refuses" $
        withStore [] (const (Answers (Flow.Error "This agent is still named by a contract."))) $ \port asked ->
            withGateway port $ \engine -> do
                outcomes <- submit engine `flip` map (RemovedAgent . number) [1, 2] =<< bySeven
                outcomes `shouldBe` [Refused "This agent is still named by a contract.", Refused "Not sent: an earlier fact of this request was refused."]
                map payload <$> asked `shouldReturn` [RemovedAgent (number 1)]

    it "sends the rest of a request without waiting when a fact has no answer in time, and says all are pending" $
        withStore [] (const StaysSilent) $ \port asked ->
            withGateway port $ \engine -> do
                outcomes <- submit engine `flip` map (RemovedAgent . number) [1, 2, 3] =<< bySeven
                outcomes `shouldBe` [Pending, Pending, Pending]
                eventually ((== 3) . length <$> asked)
                sent <- asked
                map payload sent `shouldBe` map (RemovedAgent . number) [1, 2, 3]
                -- each fact is dated after the one before: sorted by time, they keep their order
                map (when . metadata) sent `shouldSatisfy` (\times -> and (zipWith (<) times (drop 1 times)))

    it "lets a command decide on what was sent and has no answer yet, while a query still reads what is answered" $
        withStore [] (const StaysSilent) $ \port asked ->
            withGateway port $ \engine -> do
                outcomes <- submit engine `flip` [RemovedAgent (number 1)] =<< bySeven
                outcomes `shouldBe` [Pending]
                sent <- asked
                readState engine `shouldReturn` map messageId sent
                deciding engine pure `shouldReturn` concat [messageId <$> [m, setFlow Flow.Processed m] | m <- sent]

    it "asks again, when the connection comes back, what had no answer" $
        withStore [] (\nth -> if nth == 1 then HangsUp else Answers Flow.Processed) $ \port asked ->
            withGateway port $ \engine -> do
                outcomes <- submit engine `flip` [RemovedAgent (number 1)] =<< bySeven
                outcomes `shouldBe` [Pending]
                eventually ((== 2) . length <$> readState engine)
                sent <- asked
                map messageId sent `shouldBe` map messageId (take 1 sent <> take 1 sent)
                readState engine `shouldReturn` concat [messageId <$> [m, setFlow Flow.Processed m] | m <- take 1 sent]

    it "refuses at once when the store cannot be reached" $ do
        link <- newLink hold []
        outcomes <- submit (storeEngine (at 1) anything link) `flip` [RemovedAgent (number 1)] =<< bySeven
        outcomes `shouldBe` [Refused "The store cannot be reached, so this fact was not sent. Try again later."]

-- | A test that waits for something that never comes fails, it does not hang.
within :: IO () -> IO ()
within test = timeout 20000000 test >>= maybe (expectationFailure "something was expected and never came") pure

-- | Wait until a condition holds: the time limit of the test ends a wait that never does.
eventually :: IO Bool -> IO ()
eventually holds = holds >>= \done -> unless done (threadDelay 20000 >> eventually holds)

number :: Int -> UUID
number = UUID.fromWords64 0 . fromIntegral

-- | The removal of an agent, as the journal holds it under a flow.
fact :: Flow.MessageFlow -> Int -> Message
fact flow n = Message Metadata{uuid = number n, when = fromIntegral n, from = [Service.Front], flow, author = Nothing, status = Nothing} (RemovedAgent (number n))

-- | The state of these tests: what was taken in, in order.
hold :: Message -> [MessageId] -> [MessageId]
hold msg held = held <> [messageId msg]

-- | A request made by the agent number 7.
bySeven :: IO Context
bySeven = newContext (callerNamed (UUID.toText (number 7)))

-- | The store at a port of this machine, with a fifth of a second of patience.
at :: Int -> Store
at port = Store{host = "127.0.0.1", port, patience = 200000}

-- | Rules that accept every fact.
anything :: Context -> s -> Payload -> Either Text s
anything _ held _ = Right held

-- | The gateway linked to the store at a port, once it holds its journal.
withGateway :: Int -> (Engine [MessageId] -> IO a) -> IO a
withGateway port test = do
    link <- newLink hold []
    bracket (forkIO (stayConnected (at port) link)) killThread $ \_ -> waitForSync link >> test (storeEngine (at port) anything link)

-- | What the played store does with a request.
data Reply = Answers Flow.MessageFlow | StaysSilent | HangsUp

{- | A store played on a free port. It holds a journal, and does with each
request what is said for the connection it came through, the first being
number 1. The test is given the port, and a way to read the requests received
so far.
-}
withStore :: [Message] -> (Int -> Reply) -> (Int -> IO [Message] -> IO a) -> IO a
withStore journal reply test = bracket (WS.makeListenSocket "127.0.0.1" 0) close $ \listening -> do
    connections <- newIORef 0
    asked <- newIORef []
    port <- fromIntegral <$> socketPort listening
    bracket (forkIO (forever (accept listening >>= void . forkIO . serve connections asked . fst))) killThread $ \_ ->
        test port (readIORef asked)
  where
    serve connections asked socket =
        handle (\(_ :: WS.ConnectionException) -> pure ()) (WS.makePendingConnection socket WS.defaultConnectionOptions >>= WS.acceptRequest >>= played connections asked)
            `finally` close socket
    played :: IORef Int -> IORef [Message] -> WS.Connection -> IO ()
    played connections asked conn = do
        hello <- receive conn
        nth <- atomicModifyIORef' connections (\n -> (n + 1, n + 1))
        case announced (payload hello) of
            Nothing -> fail "the gateway did not start by saying what it holds"
            Just holding -> do
                mapM_ (send conn) [msg | msg <- journal, messageId msg `Set.notMember` uuids holding]
                send conn (endOfSync Service.Store hello holding)
                answering nth asked conn
    answering nth asked conn = do
        msg <- receive conn
        modifyIORef' asked (<> [msg])
        case reply nth of
            Answers flow -> send conn (setFlow flow (setCreator Service.Rules msg)) >> answering nth asked conn
            StaysSilent -> answering nth asked conn
            HangsUp -> pure ()

send :: WS.Connection -> Message -> IO ()
send conn = WS.sendTextData conn . JSON.encode

receive :: WS.Connection -> IO Message
receive conn = WS.receiveData conn >>= either fail pure . JSON.eitherDecode
