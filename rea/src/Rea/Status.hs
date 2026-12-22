{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}

{- | What counts (ADR 0035): the state the views read, without the events,
the commitments and the contracts that are proposed or cancelled.
-}
module Rea.Status (
    counted,
    countedBut,
    countsIn,
    needs,
    proposed,
    unchecked,
    waits,
) where

import Commitment.Commitment (Commitment (..))
import Contract.Contract (Contract (..))
import Data.Foldable (toList)
import Data.Map.Strict qualified as Map
import Data.Maybe (mapMaybe)
import Data.Set (Set)
import Data.Set qualified as Set
import Data.UUID (UUID)
import Event.Event (Event (..))
import Payload (Payload (..))
import Rea.State (State (..), apply)
import Status (Answer (..), Born (..), Status (..))
import Status qualified

{- | Whether the views count that item: an item that has no status counts,
and a commitment only if what it names does: its contract, the commitment it
is exchanged for, the one it is made within.
-}
countsIn :: State -> UUID -> Bool
countsIn s u = maybe True Status.counts (Map.lookup u s.statuses) && all (countsIn s) (needs s u)

-- | What a commitment names and cannot count without: its contract, the commitment it is given in return for, the one it is made within.
needs :: State -> UUID -> [UUID]
needs s u = [n | c <- toList (Map.lookup u s.commitments), n <- toList c.contract <> toList c.inReturnFor <> toList c.within]

-- | Whether an item waits for a yes: it does not count, and neither it nor what it needs is cancelled.
waits :: State -> UUID -> Bool
waits s u = not (countsIn s u) && Answered Cancelled `notElem` mapMaybe (`Map.lookup` s.statuses) (u : needs s u)

-- | Whether an item still needs a person: nobody answered, and it counts or can still count.
unchecked :: State -> UUID -> Bool
unchecked s u = case Map.lookup u s.statuses of
    Just (Born _) -> countsIn s u || waits s u
    Just (Answered _) -> False
    Nothing -> False

-- | What was entered as proposed and has no answer yet.
proposed :: State -> Set UUID
proposed s = Map.keysSet (Map.filter (== Born Proposed) s.statuses)

-- | The state without what does not count, as if it had been taken back: an event leaves with what it fulfils and the processes it belongs to.
counted :: State -> State
counted = countedBut Set.empty

{- | The same, with those items kept whatever their status, and what they
need: a fact is checked against what counts and what it names itself, so
that a debt is not left closed by a payment that was cancelled or is only
proposed.
-}

-- shortcut: once one item has a status, every event, commitment and contract is looked at on each call; keep the counted state beside the whole one when that shows
countedBut :: Set UUID -> State -> State
countedBut kept s
    | Map.null s.statuses = s
    | otherwise =
        foldr
            apply
            s
            ( [RemovedEvent e.uuid | e <- Map.elems s.events, out e.uuid]
                <> [RemovedCommitment c.uuid | c <- Map.elems s.commitments, out c.uuid]
                <> [RemovedContract c.uuid | c <- Map.elems s.contracts, out c.uuid]
            )
  where
    out u = not (countsIn s u) && u `Set.notMember` needed
    needed = grow kept (Set.toList kept)
    grow seen = \case
        [] -> seen
        u : rest -> let new = filter (`Set.notMember` seen) (needs s u) in grow (foldr Set.insert seen new) (new <> rest)
