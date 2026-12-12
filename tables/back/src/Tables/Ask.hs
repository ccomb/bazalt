{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

{- | What a browser may ask the reading service: its page, the list of the
tables and one table. Nothing else reaches the gateway, whose token lets
anyone write as any agent (@docs\/adr\/0034@): the browser names a table, and
the contract to read it with when a row opened it; the agent it is read for
is the one the service was started for.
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
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Network.HTTP.Types (Method, QueryText)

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
    | -- | a table, and the contract it is read with when a row opened it
      ReadTable UUID (Maybe UUID)
    deriving (Eq, Show)

data Refused
    = -- | nothing is served there
      NoSuchAddress
    | -- | what stands for a table, or for what it is read with, is not an identifier
      NotAnIdentifier Text
    deriving (Eq, Show)

-- | What a request asks for: its method, its path and what follows its @?@.
asked :: Method -> [Text] -> QueryText -> Either Refused Asked
asked method path query = case (method, path) of
    ("GET", []) -> Right Page
    ("GET", ["static", "app.js"]) -> Right Script
    ("GET", ["api", "tables"]) -> Right (Reading ListTables)
    ("GET", ["api", "tables", table]) -> fmap Reading (ReadTable <$> identifier table <*> traverse identifier (join (lookup "with" query)))
    _ -> Left NoSuchAddress
  where
    identifier given = maybe (Left (NotAnIdentifier given)) Right (UUID.fromText given)

-- | The operation of the gateway that answers a reading, with its input, for the agent the service was started for.
operation :: UUID -> Reading -> (Text, Value)
operation agent = \case
    ListTables -> ("list_tables", object [])
    ReadTable table with -> ("read_table", object (["table" .= table, "agent" .= agent] <> ["with" .= contract | contract <- toList with]))

sentence :: Refused -> Text
sentence = \case
    NoSuchAddress -> "Nothing is served at this address: the tables are listed at /api/tables, and one is read at /api/tables/<its identifier>."
    NotAnIdentifier given -> "\"" <> given <> "\" is not an identifier: /api/tables lists the tables, and a row that opens a table gives what to read it with."
