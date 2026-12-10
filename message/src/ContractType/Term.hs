{- | The terms of a contract type: rules agreed beforehand, from which the
amounts and the dates of what is owed follow (ADR 0023). A term is data,
never code: the engine reads it at each replay.
-}
module ContractType.Term where

import Control.Monad ((>=>))
import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Data (Data)
import Data.Time.Clock.POSIX (POSIXTime)
import Data.UUID (UUID)
import GHC.Generics (Generic)
import Json (taggedOptions)
import Scope (Scope)

-- | One rule: what triggers it, when it holds, and what it does.
data Term = Term
    { uuid :: UUID
    , trigger :: Trigger
    , since :: POSIXTime
    -- ^ A trigger fires the terms that hold on its own date.
    , ended :: Maybe POSIXTime
    -- ^ The first instant the term no longer holds, if it was ended.
    , effect :: Effect
    }
    deriving (Generic, Data, Show, Eq, Ord)

-- | What makes a term apply.
data Trigger
    = -- | A commitment in this scope is agreed.
      WhenCommitted Scope
    | -- | An event in this scope fulfils a commitment.
      WhenFulfilled Scope
    deriving (Generic, Data, Show, Eq, Ord)

-- | What a term does with the value of its trigger: what is promised in return for it.
data Effect
    = {- | Add this share of the value to what is owed in return: a tax
      invoiced with the goods.
      -}
      AddsToPrice Share
    | -- | Say when a part of what is owed in return falls due: a payment term.
      Schedules Amount
    | -- | Create a commitment of its own: a tax owed to a State.
      Creates Creation
    deriving (Generic, Data, Show, Eq, Ord)

-- | A share of a value, rounded.
data Share = Share
    { ratio :: Rational
    , roundTo :: Rational
    -- ^ The step the result is rounded to: 1/100 for the cent.
    }
    deriving (Generic, Data, Show, Eq, Ord)

-- | A part of the value of a trigger, and when it falls due.
data Amount = Amount
    { share :: Share
    , base :: Base
    , due :: [DueStep]
    -- ^ Steps from the day of the trigger to the due day, applied in order.
    }
    deriving (Generic, Data, Show, Eq, Ord)

-- | Whether an amount counts what terms have added to the price.
data Base
    = BeforeAdditions
    | WithAdditions
    deriving (Generic, Data, Show, Eq, Ord)

-- | A commitment a term creates.
data Creation = Creation
    { type_ :: UUID
    -- ^ Its commitment type.
    , provider :: Party
    , receiver :: Party
    , amount :: Amount
    , expressedIn :: Maybe UUID
    {- ^ The resource type it is promised in, when it is not that of the
    value: converted at the rate of the trigger's day.
    -}
    , among :: Scope
    {- ^ The agents it may bind: it creates nothing when a party it takes
    from the trigger is outside this scope. A State owes the tax back to
    the buyers that recover it, not to the others.
    -}
    }
    deriving (Generic, Data, Show, Eq, Ord)

-- | Who owes, or is owed, a created commitment.
data Party
    = TriggerProvider
    | TriggerReceiver
    | Named UUID
    deriving (Generic, Data, Show, Eq, Ord)

-- | One step from the date of a trigger to a due date; steps apply in order.
data DueStep
    = AddDays Int
    | EndOfMonth
    | -- | The first day, that day or later, that is this day of its month.
      NextDayOfMonth Int
    deriving (Generic, Data, Show, Eq, Ord)

-- | What the terms of a contract type apply to.
data Reach
    = -- | The clauses of the contracts of this type.
      OwnContracts
    | -- | Every exchange in the scope of each term: a tax law (ADR 0024).
      EveryExchange
    deriving (Generic, Data, Show, Eq, Ord)

-- | A term that ends before it starts holds on no day: it is not read.
instance FromJSON Term where
    parseJSON = genericParseJSON taggedOptions >=> sound
      where
        sound term
            | any (< since term) (ended term) = fail "a term cannot end before it starts"
            | otherwise = pure term

instance ToJSON Term where toJSON = genericToJSON taggedOptions
instance FromJSON Trigger where parseJSON = genericParseJSON taggedOptions
instance ToJSON Trigger where toJSON = genericToJSON taggedOptions
instance FromJSON Effect where parseJSON = genericParseJSON taggedOptions
instance ToJSON Effect where toJSON = genericToJSON taggedOptions

-- | Nothing can be rounded to a step of zero or less: such a share is not read.
instance FromJSON Share where
    parseJSON = genericParseJSON taggedOptions >=> sound
      where
        sound share
            | roundTo share > 0 = pure share
            | otherwise = fail "a share is rounded to a step above zero"

instance ToJSON Share where toJSON = genericToJSON taggedOptions
instance FromJSON Amount where parseJSON = genericParseJSON taggedOptions
instance ToJSON Amount where toJSON = genericToJSON taggedOptions
instance FromJSON Base where parseJSON = genericParseJSON taggedOptions
instance ToJSON Base where toJSON = genericToJSON taggedOptions
instance FromJSON Creation where parseJSON = genericParseJSON taggedOptions
instance ToJSON Creation where toJSON = genericToJSON taggedOptions
instance FromJSON Party where parseJSON = genericParseJSON taggedOptions
instance ToJSON Party where toJSON = genericToJSON taggedOptions

-- | A day of the month that no month has would never come: such a step is not read.
instance FromJSON DueStep where
    parseJSON = genericParseJSON taggedOptions >=> sound
      where
        sound step = case step of
            AddDays _ -> pure step
            EndOfMonth -> pure step
            NextDayOfMonth day
                | day >= 1 && day <= 31 -> pure step
                | otherwise -> fail "a day of the month goes from 1 to 31"

instance ToJSON DueStep where toJSON = genericToJSON taggedOptions
instance FromJSON Reach where parseJSON = genericParseJSON taggedOptions
instance ToJSON Reach where toJSON = genericToJSON taggedOptions
