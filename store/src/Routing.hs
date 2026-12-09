{- | Who receives what: the routing rules of the store, without any socket.
A connection is named by a key its caller chooses, and is known by the role
it announced, never by the name of its service.
-}
module Routing (
    State (..),
    emptyState,
    update,
    receives,
    recipients,
    syncBack,
) where

import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Set (Set)
import Data.Set qualified as Set
import Message (Message, Pending, getFlow, messageId, payload, trackPending)
import MessageFlow (MessageFlow (Requested))
import MessageId (MessageId)
import Payload (Connection (..), PayloadKind, Role (..), kindOf)

-- | What the store remembers of its journal.
data State = State
    { pending :: !Pending
    , known :: !(Set MessageId)
    , journal :: ![Message]
    {- ^ every message of the journal file, newest first: a connecting client
    is synced from here, never from the file another thread is appending to
    -}
    }
    deriving (Show)

emptyState :: State
emptyState = State{pending = Map.empty, known = Set.empty, journal = []}

{- | Record a message of the journal. An answer closes its request, whether
it is @Processed@ or @Error@.
-}
update :: State -> Message -> State
update state msg =
    State
        { pending = trackPending msg (pending state)
        , known = Set.insert (messageId msg) (known state)
        , journal = msg : journal state
        }

{- | Whether a connection with this role is sent a new message: an interface
is sent every message, a processor the requests of the kinds it handles.
-}
receives :: Role -> Message -> Bool
receives Interface _ = True
receives (Processor kinds) msg = getFlow msg == Requested && msg `isOf` kinds

-- | The connections a new message is sent to. Never the one it came from.
recipients :: (Ord c) => c -> Map c Role -> Message -> Set c
recipients sender roles msg = Map.keysSet . Map.filter (`receives` msg) $ Map.delete sender roles

{- | What a connection that announces itself is sent back: the journal
messages it lacks, oldest first. An interface is sent any message it does
not hold; a processor only those of its kinds, whatever their flow, since it
rebuilds its state from them.
-}
syncBack :: Connection -> State -> [Message]
syncBack connection = reverse . filter lacked . journal
  where
    lacked msg = concerns (role connection) msg && messageId msg `Set.notMember` uuids connection
    concerns Interface _ = True
    concerns (Processor kinds) msg = msg `isOf` kinds

isOf :: Message -> Set PayloadKind -> Bool
isOf = Set.member . kindOf . payload
