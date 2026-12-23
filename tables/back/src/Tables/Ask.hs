{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | What a browser may ask the service: its page, the list of the tables,
one table, what is to be checked, and a yes or a no to one item of it.
Nothing else reaches the gateway, whose token lets anyone write as any agent
(@docs\/adr\/0034@, @docs\/adr\/0039@): the browser names a table, the
contract to read it with when a row opened it and the day to read it as of,
or the item it answers; the agent all is read for is the one the service was
started for, and the one an answer is written for is named by the proxy.
-}
module Tables.Ask (
    Asked (..),
    Reading (..),
    Person (..),
    Answer (..),
    Refused (..),
    asked,
    operation,
    answering,
    speaking,
    sentence,
) where

import Control.Monad (join)
import Data.Aeson (Value, object, (.=))
import Data.ByteString (ByteString)
import Data.ByteString.Char8 qualified as BC
import Data.Foldable (toList)
import Data.Maybe (isNothing)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Calendar (Day)
import Data.Time.Format.ISO8601 (iso8601ParseM)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Network.HTTP.Types (HeaderName, Method, QueryText, RequestHeaders)

data Asked
    = -- | the page
      Page
    | -- | the program of the page
      Script
    | -- | the stylesheet of the page
      Style
    | -- | what the gateway is asked for
      Reading Reading
    | -- | whether who asks may answer what is to be checked
      MayAnswer Bool
    | -- | the answer of a person to an item: there is none without that person
      Answering Person Answer UUID
    deriving (Eq, Show)

-- | The readings of the gateway a browser can reach: there is no other.
data Reading
    = ListTables
    | -- | a table, the contract it is read with when a row opened it, and the day it is read as of when it is not today
      ReadTable UUID (Maybe UUID) (Maybe Day)
    | -- | what an assistant entered and no person has answered yet
      ListToCheck
    deriving (Eq, Show)

{- | Who the proxy says makes the request, and the status it gives to what
that agent enters: nothing else tells an assistant from a person.
-}
data Person = Person
    { agent :: UUID
    , status :: Maybe ByteString
    }
    deriving (Eq, Show)

data Answer = Yes | No
    deriving (Eq, Show)

data Refused
    = -- | nothing is served there
      NoSuchAddress
    | -- | an answer is given and the proxy names no agent, or not by its identifier
      NamesNoOne
    | -- | what stands for a table, or for what it is read with, is not an identifier
      NotAnIdentifier Text
    | -- | what stands for the day a table is read as of is not a day
      NotADay Text
    deriving (Eq, Show)

{- | What a request asks for: its method, its path, what follows its @?@ and
its headers. An answer is a @PUT@: a browser sends none for the page of
another site, which could otherwise answer as the person the proxy names.
-}
asked :: Method -> [Text] -> QueryText -> RequestHeaders -> Either Refused Asked
asked method path query headers = case (method, path) of
    ("GET", []) -> Right Page
    ("GET", ["static", "app.js"]) -> Right Script
    ("GET", ["static", "style.css"]) -> Right Style
    ("GET", ["api", "tables"]) -> Right (Reading ListTables)
    ("GET", ["api", "tables", table]) -> fmap Reading (ReadTable <$> identifier table <*> traverse identifier (given "with") <*> traverse day (given "as_of"))
    ("GET", ["api", "to-check"]) -> Right (Reading ListToCheck)
    ("GET", ["api", "me"]) -> Right (MayAnswer (any (isNothing . (.status)) person))
    ("PUT", ["api", "to-check", item, "yes"]) -> answered Yes item
    ("PUT", ["api", "to-check", item, "no"]) -> answered No item
    _ -> Left NoSuchAddress
  where
    given name = join (lookup name query)
    answered answer item = Answering <$> maybe (Left NamesNoOne) Right person <*> pure answer <*> identifier item
    person = (\agent -> Person{agent, status = lookup statusHeader headers}) <$> (UUID.fromASCIIBytes . BC.strip =<< lookup agentHeader headers)
    identifier said = maybe (Left (NotAnIdentifier said)) Right (UUID.fromText said)
    day said = maybe (Left (NotADay said)) Right (iso8601ParseM (T.unpack said))

-- | The operation of the gateway that answers a reading, with its input, for the agent the service was started for.
operation :: UUID -> Reading -> (Text, Value)
operation agent = \case
    ListTables -> ("list_tables", object [])
    ReadTable table with asOf -> ("read_table", object (["table" .= table, "agent" .= agent] <> ["with" .= contract | contract <- toList with] <> ["as_of" .= day | day <- toList asOf]))
    ListToCheck -> ("list_statuses", object ["to_check" .= True, "agent" .= agent])

-- | The operation of the gateway that gives an answer to an item, with its input.
answering :: Answer -> UUID -> (Text, Value)
answering answer item = (named, object ["id" .= item])
  where
    named = case answer of
        Yes -> "validate_item"
        No -> "cancel_item"

-- | The headers by which the gateway knows that person, as the proxy gave them.
speaking :: Person -> RequestHeaders
speaking person = (agentHeader, UUID.toASCIIBytes person.agent) : [(statusHeader, status) | status <- toList person.status]

-- | The headers in which the proxy names who makes a request, the same as those of the gateway.
agentHeader, statusHeader :: HeaderName
agentHeader = "X-Bazalt-Agent"
statusHeader = "X-Bazalt-Status"

sentence :: Refused -> Text
sentence = \case
    NoSuchAddress -> "Nothing is served at this address: the tables are listed at /api/tables, one is read at /api/tables/<its identifier>, what is to be checked is listed at /api/to-check, and an item of it is answered with PUT at /api/to-check/<its identifier>/yes or /no."
    NamesNoOne -> "Nobody is named for this request, so it can only read: the proxy in front of this service must say, in the header X-Bazalt-Agent, the identifier of the agent that answers."
    NotAnIdentifier given -> "\"" <> given <> "\" is not an identifier: /api/tables lists the tables, a row that opens a table gives what to read it with, and /api/to-check lists what can be answered."
    NotADay said -> "\"" <> said <> "\" is not a day: a table is read as of a day written like 2026-05-31, or as of today when none is given."
