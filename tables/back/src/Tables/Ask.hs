{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

{- | What a browser may ask the reading service: its page, the list of the
tables, one table and what is to be checked. Nothing else reaches the
gateway, whose token lets anyone write as any agent (@docs\/adr\/0034@):
the browser names a table, the contract to read it with when a row opened it
and the day to read it as of; the agent all is read for is the one the
service was started for.
-}
module Tables.Ask (
    Asked (..),
    Reading (..),
    Refused (..),
    asked,
    operation,
    sentence,
) where

import Control.Monad (join)
import Data.Aeson (Value, object, (.=))
import Data.Foldable (toList)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Calendar (Day)
import Data.Time.Format.ISO8601 (iso8601ParseM)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Network.HTTP.Types (Method, QueryText)

data Asked
    = -- | the page
      Page
    | -- | the program of the page
      Script
    | -- | the stylesheet of the page
      Style
    | -- | what the gateway is asked for
      Reading Reading
    deriving (Eq, Show)

-- | The readings of the gateway a browser can reach: there is no other.
data Reading
    = ListTables
    | -- | a table, the contract it is read with when a row opened it, and the day it is read as of when it is not today
      ReadTable UUID (Maybe UUID) (Maybe Day)
    | -- | what an assistant entered and no person has answered yet
      ListToCheck
    deriving (Eq, Show)

data Refused
    = -- | nothing is served there
      NoSuchAddress
    | -- | what stands for a table, or for what it is read with, is not an identifier
      NotAnIdentifier Text
    | -- | what stands for the day a table is read as of is not a day
      NotADay Text
    deriving (Eq, Show)

-- | What a request asks for: its method, its path and what follows its @?@.
asked :: Method -> [Text] -> QueryText -> Either Refused Asked
asked method path query = case (method, path) of
    ("GET", []) -> Right Page
    ("GET", ["static", "app.js"]) -> Right Script
    ("GET", ["static", "style.css"]) -> Right Style
    ("GET", ["api", "tables"]) -> Right (Reading ListTables)
    ("GET", ["api", "tables", table]) -> fmap Reading (ReadTable <$> identifier table <*> traverse identifier (given "with") <*> traverse day (given "as_of"))
    ("GET", ["api", "to-check"]) -> Right (Reading ListToCheck)
    _ -> Left NoSuchAddress
  where
    given name = join (lookup name query)
    identifier said = maybe (Left (NotAnIdentifier said)) Right (UUID.fromText said)
    day said = maybe (Left (NotADay said)) Right (iso8601ParseM (T.unpack said))

-- | The operation of the gateway that answers a reading, with its input, for the agent the service was started for.
operation :: UUID -> Reading -> (Text, Value)
operation agent = \case
    ListTables -> ("list_tables", object [])
    ReadTable table with asOf -> ("read_table", object (["table" .= table, "agent" .= agent] <> ["with" .= contract | contract <- toList with] <> ["as_of" .= day | day <- toList asOf]))
    ListToCheck -> ("list_statuses", object ["to_check" .= True, "agent" .= agent])

sentence :: Refused -> Text
sentence = \case
    NoSuchAddress -> "Nothing is served at this address: the tables are listed at /api/tables, one is read at /api/tables/<its identifier>, and what is to be checked is listed at /api/to-check."
    NotAnIdentifier given -> "\"" <> given <> "\" is not an identifier: /api/tables lists the tables, and a row that opens a table gives what to read it with."
    NotADay said -> "\"" <> said <> "\" is not a day: a table is read as of a day written like 2026-05-31, or as of today when none is given."
