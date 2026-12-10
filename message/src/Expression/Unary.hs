module Expression.Unary where

import Control.Monad ((>=>))
import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Data (Data)
import GHC.Generics (Generic)
import Json (taggedOptions)

data Operator
    = Neg
    | Inv
    | -- | To a multiple of a step: a step of 1 for the unit, of 1/100 for the cent.
      Round {step :: Rational, way :: Way}
    deriving (Generic, Data, Show, Eq, Ord)

-- | Which multiple of the step a quantity between two of them is brought to.
data Way
    = -- | The nearest one, a half going away from zero: 202.50 is 203 to the unit.
      Nearest
    | -- | The one above: 202.01 is 203 to the unit.
      Up
    | -- | The one below: 202.99 is 202 to the unit.
      Down
    deriving (Generic, Data, Show, Eq, Ord, Enum, Bounded)

instance FromJSON Way where
    parseJSON = genericParseJSON taggedOptions

instance ToJSON Way where
    toJSON = genericToJSON taggedOptions

-- | Nothing can be rounded to a step of zero or less: such an operator is not read.
instance FromJSON Operator where
    parseJSON = genericParseJSON taggedOptions >=> sound
      where
        sound op = case op of
            Neg -> pure op
            Inv -> pure op
            Round s _
                | s > 0 -> pure op
                | otherwise -> fail "a quantity is rounded to a step above zero"

instance ToJSON Operator where
    toJSON = genericToJSON taggedOptions
