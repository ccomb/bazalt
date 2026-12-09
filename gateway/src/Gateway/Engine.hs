{- | The seam between the gateway and the engine behind it.

The gateway needs two things from an engine: its state as it is now, and a
way to hand it the messages a command wants written. Everything else, where
the state comes from and how a message travels, stays on the other side.
-}
module Gateway.Engine (
    Engine (..),
    Answer (..),
    execute,
    newContext,
    inMemoryEngine,
) where

import Data.Aeson (Value, parseJSON, toJSON)
import Data.Aeson.Types (parseEither)
import Data.Bifunctor (first)
import Data.IORef (atomicModifyIORef', newIORef, readIORef)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Clock.POSIX (getPOSIXTime)
import Data.UUID.V4 (nextRandom)
import Gateway.Operation (Caller, Context (..), Operation, Outcome (..), Refusal (..), RequestId (..), Run (..), run)
import Payload (Payload, factKinds, kindOf)

-- | An engine whose state is an @s@.
data Engine s = Engine
    { readState :: IO s
    -- ^ The state as it is now.
    , submit :: forall t. (Traversable t) => Context -> t Payload -> IO (t Outcome)
    {- ^ Hand over the messages of one command, and say what became of each.
    The answer has the shape of what was handed over, whatever the engine
    does: one outcome for each message, in the same place.
    -}
    }

-- | What running an operation gave.
data Answer
    = -- | The output of a query.
      Output Value
    | -- | The messages of a command, each with what became of it.
      Outcomes [(Payload, Outcome)]

-- | Run an operation on an input: a query on the state as it is, a command by handing its messages to the engine.
execute :: Engine s -> Context -> Operation s -> Value -> IO (Either Refusal Answer)
execute engine context operation input = do
    state <- readState engine
    case run operation of
        Query answer -> pure (Output <$> answer context state input)
        Command decide -> traverse written (decide context state input >>= traverse sound)
  where
    written :: [Payload] -> IO Answer
    written payloads = Outcomes . zip payloads <$> submit engine context payloads

{- | A message as the journal would read it back. The decoders of @message@
refuse some values its types let a program build, such as a rounding step of
zero: a command that would write one is refused whole, before anything is
written, with the reason the decoder gives. The handshake of a connection is
refused too: it is not a fact, and the store would take it for the gateway
announcing itself again.
-}
sound :: Payload -> Either Refusal Payload
sound fact
    | kindOf fact `Set.notMember` factKinds = Left (Unprocessable (T.pack "A request writes facts, and the handshake of a connection is not one."))
    | otherwise = first (Unprocessable . T.pack . ("The ontology refuses a fact this request would write. " <>)) (parseEither parseJSON (toJSON fact))

-- | The context of a request arriving now, with an identifier of its own.
newContext :: Maybe Caller -> IO Context
newContext caller = Context caller . RequestId <$> nextRandom <*> getPOSIXTime

{- | An engine that lives in memory, for tests: its state is the starting one
changed by every message the given function accepts, and a message it refuses
comes back refused with its reason.
-}
inMemoryEngine :: (Context -> s -> Payload -> Either Text s) -> s -> IO (Engine s)
inMemoryEngine apply initial = do
    state <- newIORef initial
    pure
        Engine
            { readState = readIORef state
            , submit = \context -> traverse (atomicModifyIORef' state . step context)
            }
  where
    step context payload current = either (\why -> (current, Refused why)) (,Processed) (apply context current payload)
