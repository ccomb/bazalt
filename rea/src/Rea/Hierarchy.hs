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
    groupLineage,
    groupsOf,
    heldBy,
    heldOn,
    groupsOn,
    namedTogether,
    within,
) where

import Data.Containers.ListUtils (nubOrd)
import Data.List (intersect)
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.Time.Calendar (Day, addDays)
import Data.Time.Clock.POSIX (POSIXTime)
import Data.UUID (UUID)
import Group.Group qualified as Group
import Rea.Calendar (startOf)
import Rea.State.Types (Entry (..), LinkKey (..), Standing (..), State (..))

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

-- | A group, then its parent, and so on upwards. A group met a second time ends the walk.
groupLineage :: State -> UUID -> [UUID]
groupLineage s = go Set.empty
  where
    go seen u
        | u `Set.member` seen = []
        | otherwise = u : maybe [] (go (Set.insert u seen)) (parentOf s u)

-- | The parent of a group (@Tree.parentOf@).
parentOf :: State -> UUID -> Maybe UUID
parentOf s u = Map.lookup u s.groups >>= (.parent)

-- | The groups an item is in once every link is counted, whatever its day (@Group.groupsOf@).
groupsOf :: State -> UUID -> [UUID]
groupsOf = standing (const True)

{- | The items a group holds once every link is counted, whatever its day.
The link of an item taken back stays in the state: only an item still in
the journal is held.
-}
heldBy :: State -> UUID -> [UUID]
heldBy s = holding (groupsOf s) s

-- | The items a group holds on a day.
heldOn :: Day -> State -> UUID -> [UUID]
heldOn day s = holding (groupsOn day s) s

holding :: (UUID -> [UUID]) -> State -> UUID -> [UUID]
holding groups s group = [item | item <- nubOrd [item | LinkKey item into _ <- Map.keys s.grouped, into == group], item `Map.member` s.index, group `elem` groups item]

-- | The groups an item is in on a day: those the latest link of that day or before puts it in.
groupsOn :: Day -> State -> UUID -> [UUID]
groupsOn day = standing (< startOf (addDays 1 day))

{- | Whether, on a day, one group of a group type or of a type below names
two things together: an approval that names a supplier and an article.
Each is given by the items that name it: itself, its type, the types above.
-}
namedTogether :: Day -> State -> UUID -> [UUID] -> [UUID] -> Bool
namedTogether day s kind one other = any ofKind (naming one `intersect` naming other)
  where
    naming = nubOrd . concatMap (groupsOn day s)
    ofKind group = any (\g -> isAscendantOf s g.type_ kind) (Map.lookup group s.groups)

standing :: (POSIXTime -> Bool) -> State -> UUID -> [UUID]
standing counts s u =
    Map.keys . Map.filter (== In) $
        Map.fromAscListWith const [(group, way) | (LinkKey _ group since, way) <- Map.toAscList ofItem, counts since]
  where
    -- the keys sort by item first: the links of one item are one stretch of the map
    ofItem = Map.takeWhileAntitone (\(LinkKey item _ _) -> item == u) (Map.dropWhileAntitone (\(LinkKey item _ _) -> item < u) s.grouped)

{- | Whether an item is that one, is of a type below it, or is on that day in
that group or in a group below it.
-}
within :: Day -> State -> UUID -> UUID -> Bool
within day s item above = isAscendantOf s item above || any (elem above . groupLineage s) (groupsOn day s item)
