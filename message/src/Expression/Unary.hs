module Expression.Unary where

import Control.Monad ((>=>))
import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON)
import Data.Data (Data)
import GHC.Generics (Generic)
import Json (taggedOptions)

data Operator
    = Neg
    | Inv
    | -- | To the nearest multiple of a step, a half going away from zero: a step of 1 for the unit, of 1/100 for the cent.
      Round {step :: Rational}
    deriving (Generic, Data, Show, Eq, Ord)

-- | Nothing can be rounded to a step of zero or less: such an operator is not read.
instance FromJSON Operator where
    parseJSON = genericParseJSON taggedOptions >=> sound
      where
        sound op = case op of
            Neg -> pure op
            Inv -> pure op
            Round s
                | s > 0 -> pure op
                | otherwise -> fail "a quantity is rounded to a step above zero"

instance ToJSON Operator where
    toJSON = genericToJSON taggedOptions
