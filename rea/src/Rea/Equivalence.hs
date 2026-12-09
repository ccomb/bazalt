{-# LANGUAGE OverloadedRecordDot #-}

-- | What a resource type is worth in another one (ADR 0008).
module Rea.Equivalence (
    convert,
) where

import Control.Applicative ((<|>))
import Data.Map.Strict qualified as Map
import Data.Time.Calendar (Day, addDays)
import Data.UUID (UUID)
import Rea.Calendar (startOf)
import Rea.Problem (Problem (..))
import Rea.State (EquivalenceKey (..), State (..))
import ResourceType.Equivalence (Equivalence (..))

{- | A quantity of a resource type counted in another one, on a day: with
the latest equivalence observed between the two by then, read either way.
Equivalences are not chained: dollars turn into euros only if a rate says so
directly.
-}
convert :: State -> Day -> UUID -> UUID -> Rational -> Either Problem Rational
convert s day from to quantity
    | from == to = Right quantity
    | otherwise = maybe (Left (NoEquivalence from to day)) Right (direct <|> backwards)
  where
    direct = (quantity *) <$> rate from to
    backwards = rate to from >>= \factor -> if factor == 0 then Nothing else Just (quantity / factor)
    -- keys sort by pair then by date: the one just below the next day is the latest that holds
    rate a b = case Map.lookupLT (EquivalenceKey a b (startOf (addDays 1 day))) s.equivalences of
        Just (EquivalenceKey a' b' _, e) | a' == a && b' == b -> Just e.factor
        _ -> Nothing
