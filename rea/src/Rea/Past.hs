{-# LANGUAGE OverloadedRecordDot #-}

-- | The journal as it stood on an earlier day.
module Rea.Past (
    asOf,
) where

import Commitment.Commitment (Commitment (..))
import Commitment.Fulfilment (Fulfilment (..))
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.Time.Calendar (Day)
import Data.Time.Clock.POSIX (POSIXTime)
import Event.Event (Event (..))
import Payload (Payload (..))
import Process.Reconcile (Reconciliation (..))
import Rea.Calendar (dayOf)
import Rea.State (State (..), apply)

{- | The state at the end of a day: without the events that occurred later,
the commitments agreed later, and what links to them. The configuration is
the one of today.
-}
asOf :: Day -> State -> State
asOf day s =
    earlier
        { fulfilments = Map.filter (\f -> kept f.event && kept f.commitment) earlier.fulfilments
        , reconciliations = Map.filter (\r -> kept r.event) earlier.reconciliations
        }
  where
    late :: POSIXTime -> Bool
    late instant = dayOf instant > day
    lateEvents = [e.uuid | e <- Map.elems s.events, late e.when]
    lateCommitments = [c.uuid | c <- Map.elems s.commitments, late c.agreed]
    gone = Set.fromList (lateEvents <> lateCommitments)
    kept = (`Set.notMember` gone)
    earlier = foldr apply s (map RemovedEvent lateEvents <> map RemovedCommitment lateCommitments)
