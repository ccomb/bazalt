{- | How a sequence is numbered: the rule 'ident' applies to each identifier
it is asked for, kept here so that an interface can be tried against it.
-}
module Ident.Numbering (
    number,
    given,
) where

import Data.Map.Strict qualified as Map
import Data.Maybe qualified as Maybe
import Data.Text qualified as T
import Ident.Fragment (Fragment (..))

-- | Give a sequence its next number. Every other fragment is kept as it is.
number :: Map.Map T.Text Int -> Fragment -> (Map.Map T.Text Int, Fragment)
number numbers fragment = case fragment of
    Sequence name padding step start _ ->
        let next = step + Maybe.fromMaybe start (Map.lookup name numbers)
         in (Map.insert name next numbers, Sequence name padding step start (Just next))
    Free _ -> kept
    Fixed _ -> kept
    Existing _ _ -> kept
    YYYY _ -> kept
    YY _ -> kept
    MMMM _ -> kept
    MM _ -> kept
    Weekday _ -> kept
    DoM _ -> kept
    Hour _ -> kept
    Minute _ -> kept
    Second _ -> kept
    DateFrom _ _ -> kept
  where
    kept = (numbers, fragment)

-- | Remember the number an answer gave to a sequence. No other fragment carries one.
given :: Map.Map T.Text Int -> Fragment -> Map.Map T.Text Int
given numbers fragment = case fragment of
    Sequence name _ _ _ (Just n) -> Map.insert name n numbers
    Sequence _ _ _ _ Nothing -> numbers
    Free _ -> numbers
    Fixed _ -> numbers
    Existing _ _ -> numbers
    YYYY _ -> numbers
    YY _ -> numbers
    MMMM _ -> numbers
    MM _ -> numbers
    Weekday _ -> numbers
    DoM _ -> numbers
    Hour _ -> numbers
    Minute _ -> numbers
    Second _ -> numbers
    DateFrom _ _ -> numbers
