{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

module Message where

import Control.Exception (IOException, try)
import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Aeson qualified as JSON
import Data.Bifunctor (first)
import Data.ByteString.Char8 qualified as BS
import Data.ByteString.Lazy (toStrict)
import Data.Data (Data)
import Data.List qualified as List
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (listToMaybe)
import Data.Set qualified as Set
import Data.Text qualified as T
import Data.Text.Encoding (decodeUtf8)
import Data.Text.IO qualified as IO (appendFile)
import Data.Text.IO qualified as TIO
import Data.Time.Clock.POSIX (POSIXTime)
import Data.UUID (UUID)
import GHC.Generics (Generic)
import Ident.Fragment (Fragment)
import Ident.Identifier (fragments)
import Json (taggedOptions)
import MessageFlow (MessageFlow (..))
import MessageId (MessageId)
import Metadata (Metadata, flow, from, uuid, when)
import Payload (Connection (..), Payload (..))
import Service (Service)
import System.Directory (doesFileExist)
import System.Exit (exitFailure)
import System.IO (stderr)

data Message = Message {meta :: Metadata, load :: Payload}
    deriving (Generic, Data, Show, Eq, Ord)

instance FromJSON Message where
    parseJSON = genericParseJSON taggedOptions

instance ToJSON Message where
    toJSON = genericToJSON taggedOptions

payload :: Message -> Payload
payload (Message _ p) = p

metadata :: Message -> Metadata
metadata (Message m _) = m

messageId :: Message -> MessageId
messageId (Message m _) = (uuid m, flow m)

isAfter :: POSIXTime -> Message -> Bool
isAfter t msg = when (metadata msg) > t

getFlow :: Message -> MessageFlow
getFlow = flow . metadata

setFlow :: MessageFlow -> Message -> Message
setFlow flow (Message m p) = Message m{flow = flow} p

setCreator :: Service -> Message -> Message
setCreator origin (Message m p) = Message m{from = List.singleton origin} p

-- | The service that created the message, unless its visit trail is empty.
creator :: Message -> Maybe Service
creator = listToMaybe . from . metadata

addVisited :: Service -> Message -> Message
addVisited origin (Message m p) = Message m{from = from m ++ [origin]} p

dropLastVisited :: Message -> Message
dropLastVisited (Message m p) = Message m{from = reverse $ drop 1 $ reverse $ from m} p

-- | The requests still waiting for their answer, by the uuid they share with it.
type Pending = Map UUID Message

{- | The waiting requests in the order they were made, and by uuid within the
same instant. The map alone gives them by uuid, which says nothing of time:
replayed that way, the removal of a thing can arrive before its creation.
-}
oldestFirst :: Pending -> [Message]
oldestFirst = List.sortOn (when . metadata) . Map.elems

-- | A request waits until its answer arrives, be it 'Processed' or 'Error'.
trackPending :: Message -> Pending -> Pending
trackPending msg = case getFlow msg of
    Requested -> Map.insert request msg
    Processed -> Map.delete request
    Error _ -> Map.delete request
  where
    request = uuid (metadata msg)

{- | The answer that ends a sync: the handshake, marked 'Processed' by the
service that answered it, without the list of messages the client holds.
-}
endOfSync :: Service -> Message -> Connection -> Message
endOfSync by (Message m _) connection =
    Message m{from = [by], flow = Processed} (InitiatedConnection connection{uuids = Set.empty})

appendMessage :: FilePath -> Message -> IO ()
appendMessage f msg = do
    -- TODO use decodeUtf8' to avoid errors
    IO.appendFile f $! decodeUtf8 (toStrict $ JSON.encode msg) `T.append` "\n"
    putStrLn "Message stored"

{- | Why a service cannot start on a journal. It never starts on a partial
journal: it would rebuild a state that silently misses facts. Nor on one it
cannot open to append to: it would lose each fact it receives.
-}
data JournalError
    = Unreadable FilePath T.Text
    | BadLine FilePath Int T.Text
    | Unwritable FilePath T.Text
    deriving (Eq, Show)

describeJournalError :: JournalError -> T.Text
describeJournalError = \case
    Unreadable f err -> T.pack f <> ": unreadable journal: " <> err
    BadLine f n err -> T.pack f <> ", line " <> T.pack (show n) <> ": " <> err
    Unwritable f err -> T.pack f <> ": this journal cannot be written: " <> err

-- | Read the whole journal. A missing file is an empty journal.
readMessages :: FilePath -> IO (Either JournalError [Message])
readMessages f = do
    exists <- doesFileExist f
    if exists
        then either (Left . Unreadable f . T.pack . show) (parseJournal f) <$> try @IOException (BS.readFile f)
        else pure (Right [])

parseJournal :: FilePath -> BS.ByteString -> Either JournalError [Message]
parseJournal f = traverse decodeLine . zip [1 ..] . BS.lines
  where
    decodeLine (n, l) = first (BadLine f n . T.pack) $ JSON.eitherDecodeStrict l

{- | Whether the journal can be opened to append to it: its folder exists and
the file may be written. A missing file is created, empty. A full disk is
not seen here.
-}
writable :: FilePath -> IO (Either JournalError ())
writable f = first (Unwritable f . T.pack . show) <$> try @IOException (IO.appendFile f T.empty)

{- | Read the journal at boot, or stop the service, naming the faulty line
or saying that the journal cannot be written.
-}
loadJournal :: FilePath -> IO [Message]
loadJournal f = liftA2 (<*) (readMessages f) (writable f) >>= either (\err -> TIO.hPutStrLn stderr (describeJournalError err) >> exitFailure) pure

getFragments :: Message -> [Fragment]
getFragments (Message _ p) = case p of
    AddedIdentifier i -> fragments i
    _ -> []

setFragments :: [Fragment] -> Message -> Message
setFragments fragments (Message m p) = case p of
    AddedIdentifier i -> Message m $ AddedIdentifier i{fragments = fragments}
    _ -> Message m p
