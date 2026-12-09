{-# LANGUAGE OverloadedRecordDot #-}

-- | The journal as it stood on an earlier day.
module Rea.Past (
    asOf,
) where

import Commitment.Commitment (Commitment (..))
import Data.Map.Strict qualified as Map
import Data.Time.Calendar (Day)
import Data.Time.Clock.POSIX (POSIXTime)
import Event.Event (Event (..))
import Payload (Payload (..))
import Rea.Calendar (dayOf)
import Rea.State (State (..), apply)

{- | The state at the end of a day: without the events that occurred later,
the commitments agreed later, and what links to them. The configuration is
the one of today.
-}
asOf :: Day -> State -> State
asOf day s = foldr apply s ([RemovedEvent e.uuid | e <- Map.elems s.events, late e.when] <> [RemovedCommitment c.uuid | c <- Map.elems s.commitments, late c.agreed])
  where
    late :: POSIXTime -> Bool
    late instant = dayOf instant > day
