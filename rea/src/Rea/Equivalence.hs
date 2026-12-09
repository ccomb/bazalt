{-# LANGUAGE OverloadedRecordDot #-}

-- | What a resource type is worth in another one (ADR 0008).
module Rea.Equivalence (
    convert,
) where

import Data.List (sortOn)
import Data.Map.Strict qualified as Map
import Data.Maybe (listToMaybe)
import Data.Ord (Down (..))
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
    | otherwise = maybe (Left (NoEquivalence from to day)) (Right . snd) (listToMaybe (sortOn (Down . fst) (direct <> backwards)))
  where
    -- the sort keeps the direct reading first when both were observed at the same instant
    direct = [(since, quantity * factor) | (since, factor) <- rate from to]
    backwards = [(since, quantity / factor) | (since, factor) <- rate to from, factor /= 0]
    -- keys sort by pair then by date: the one just below the next day is the latest that holds
    rate a b = case Map.lookupLT (EquivalenceKey a b (startOf (addDays 1 day))) s.equivalences of
        Just (EquivalenceKey a' b' since, e) | a' == a && b' == b -> [(since, e.factor)]
        _ -> []
