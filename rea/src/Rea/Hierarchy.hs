{-# LANGUAGE OverloadedRecordDot #-}

{- | What is above an item: its type, the parents of that type, its parent
group, the groups it is in. Every walk ends, even when the journal makes
an item its own ancestor.
-}
module Rea.Hierarchy (
    userTypeOf,
    lineage,
    isAscendantOf,
    parentOf,
    groupsOf,
) where

import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.UUID (UUID)
import Group.Group qualified as Group
import Group.Link qualified as GroupLink
import Rea.State.Types (Entry (..), State (..))

-- | The type of an entity, or the parent of a type (@Type.userTypeOf@).
userTypeOf :: State -> UUID -> Maybe UUID
userTypeOf s u = Map.lookup u s.index >>= (.above)

{- | The item, then its type or parent, and so on upwards. An item met a
second time ends the walk.
-}
lineage :: State -> UUID -> [UUID]
lineage s = go Set.empty
  where
    go seen u
        | u `Set.member` seen = []
        | otherwise = u : maybe [] (go (Set.insert u seen)) (userTypeOf s u)

{- | Whether the second item is the first one or is above it
(@Hierarchy.Hierarchic.isAscendantOf@ and @Typed.Typed.isAscendantOf@,
which name it from the wrong end).
-}
isAscendantOf :: State -> UUID -> UUID -> Bool
isAscendantOf s item ancestor = ancestor `elem` lineage s item

-- | The parent of a group (@Tree.parentOf@).
parentOf :: State -> UUID -> Maybe UUID
parentOf s u = Map.lookup u s.groups >>= (.parent)

-- | The groups an item was put in (@Group.groupsOf@).
groupsOf :: State -> UUID -> [UUID]
groupsOf s u = [l.group | l <- Map.elems s.grouped, l.groupable == u]
