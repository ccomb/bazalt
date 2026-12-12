{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

{- | What a browser may ask the reading service: its page, the list of the
tables and one table. Nothing else reaches the gateway, whose token lets
anyone write as any agent (@docs\/adr\/0034@): the browser names a table, and
the agent it is read for is the one the service was started for.
-}
module Tables.Ask (
    Asked (..),
    Reading (..),
    Refused (..),
    asked,
    operation,
    sentence,
) where

import Data.Aeson (Value, object, (.=))
import Data.Text (Text)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Network.HTTP.Types (Method)

data Asked
    = -- | the page
      Page
    | -- | the program of the page
      Script
    | -- | what the gateway is asked for
      Reading Reading
    deriving (Eq, Show)

-- | The readings of the gateway a browser can reach: there is no other.
data Reading
    = ListTables
    | ReadTable UUID
    deriving (Eq, Show)

data Refused
    = -- | nothing is served there
      NoSuchAddress
    | -- | what stands for a table is not an identifier
      NotAnIdentifier Text
    deriving (Eq, Show)

-- | What a request asks for.
asked :: Method -> [Text] -> Either Refused Asked
asked = \case
    "GET" -> \case
        [] -> Right Page
        ["static", "app.js"] -> Right Script
        ["api", "tables"] -> Right (Reading ListTables)
        ["api", "tables", table] -> maybe (Left (NotAnIdentifier table)) (Right . Reading . ReadTable) (UUID.fromText table)
        _ -> Left NoSuchAddress
    _ -> const (Left NoSuchAddress)

-- | The operation of the gateway that answers a reading, with its input, for the agent the service was started for.
operation :: UUID -> Reading -> (Text, Value)
operation agent = \case
    ListTables -> ("list_tables", object [])
    ReadTable table -> ("read_table", object ["table" .= table, "agent" .= agent])

sentence :: Refused -> Text
sentence = \case
    NoSuchAddress -> "Nothing is served at this address: the tables are listed at /api/tables, and one is read at /api/tables/<its identifier>."
    NotAnIdentifier given -> "\"" <> given <> "\" is not the identifier of a table: /api/tables lists them."
