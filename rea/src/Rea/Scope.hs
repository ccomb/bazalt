{-# LANGUAGE LambdaCase #-}

-- | Whether a scope lies inside another one, given the hierarchy of the state.
module Rea.Scope (
    contains,
    member,
    kindOf,
) where

import Data.UUID (UUID)
import Rea.Hierarchy (isAscendantOf)
import Rea.State.Types (State)
import Scope (Scope (..))
import Type (Type)

{- | Whether the first scope lies inside the second one
(@containsScope@ in @Scope/State.elm@).
-}
contains :: State -> Scope -> Scope -> Bool
contains s inner = \case
    Anything -> True
    Empty -> False
    IsItem t u -> parts (\t' u' -> t' == t && u' == u) (\_ _ -> False) (const False) inner
    HasUserType t u -> parts (below t u) (below t u) (const False) inner
    HasType t -> parts (\t' _ -> t' == t) (\t' _ -> t' == t) (== t) inner
    And a b -> contains s inner a && contains s inner b
    Or a b -> contains s inner a || contains s inner b
    Not a -> not (contains s inner a)
    Identified _ -> False
  where
    below t u t' u' = t' == t && isAscendantOf s u' u

{- | Whether every part of a scope passes the test of its form: an item, the
items of a user type, the items of a kind. Both sides of a combination must
pass, and a scope of any other form never does.
-}
parts :: (Type -> UUID -> Bool) -> (Type -> UUID -> Bool) -> (Type -> Bool) -> Scope -> Bool
parts item userType kind = go
  where
    go = \case
        IsItem t u -> item t u
        HasUserType t u -> userType t u
        HasType t -> kind t
        And a b -> go a && go b
        Or a b -> go a && go b
        Not _ -> False
        Identified _ -> False
        Empty -> False
        Anything -> False

-- | Whether an item is in a scope.
member :: State -> Type -> UUID -> Scope -> Bool
member s t u = contains s (IsItem t u)

-- | The kind of the items of a scope, when its form names one (@Scope.toType@).
kindOf :: Scope -> Maybe Type
kindOf = \case
    IsItem t _ -> Just t
    HasType t -> Just t
    HasUserType t _ -> Just t
    Empty -> Nothing
    Anything -> Nothing
    Identified _ -> Nothing
    And _ _ -> Nothing
    Or _ _ -> Nothing
    Not _ -> Nothing
