{-# LANGUAGE OverloadedRecordDot #-}

-- | What a resource type is worth in another one (ADR 0008).
module Rea.Equivalence (
    convert,
) where

import Data.List (sortOn)
import Data.Map.Strict qualified as Map
import Data.Ord (Down (..))
import Data.Time.Calendar (Day, addDays)
import Data.UUID (UUID)
import Rea.Calendar (startOf)
import Rea.Hierarchy (lineage)
import Rea.Problem (Problem (..))
import Rea.State (EquivalenceKey (..), State (..))
import ResourceType.Equivalence (Equivalence (..))

{- | A quantity of a resource type counted in another one, on a day: with
the latest equivalence observed between the two by then, read either way.
An equivalence said of a type holds for the types below it: the one said
of the nearest types wins, the steps up counted alike on both sides, so
that asking the other way round reads the same one. Two pairs of types as
near that give different answers are reported, never picked, whichever was
said last: a later day only replaces an equivalence between the same two
types. Equivalences are not chained: dollars turn into euros only if a
rate says so directly.
-}
convert :: State -> Day -> UUID -> UUID -> Rational -> Either Problem Rational
convert s day from to quantity
    | from == to = Right quantity
    | otherwise = case sortOn fst candidates of
        [] -> Left (NoEquivalence from to day)
        (nearest, counted) : others
            | any (\(steps, other) -> steps == nearest && other /= counted) others -> Left (AmbiguousEquivalence from to day)
            | otherwise -> Right counted
  where
    -- one candidate for each pair of types: the latest equivalence said between these two
    candidates =
        [ (up + up', counted)
        | (up, a) <- zip [0 :: Int ..] (lineage s from)
        , (up', b) <- zip [0 ..] (lineage s to)
        , (_, counted) <- take 1 (between a b)
        ]
    -- the sort keeps the direct reading first when both were observed at the same instant
    between a b = sortOn (Down . fst) ([(since, quantity * factor) | (since, factor) <- rate a b] <> [(since, quantity / factor) | (since, factor) <- rate b a, factor /= 0])
    -- keys sort by pair then by date: the one just below the next day is the latest that holds
    rate a b = case Map.lookupLT (EquivalenceKey a b (startOf (addDays 1 day))) s.equivalences of
        Just (EquivalenceKey a' b' since, e) | a' == a && b' == b -> [(since, e.factor)]
        _ -> []
