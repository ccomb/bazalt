{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}

{- | What an agent and each other agent owe each other: the schedule added
up per partner, with what was handed over beyond any promise.
-}
module Rea.Statement (
    Account (..),
    remaining,
    open,
    statement,
) where

import Commitment.Commitment (Commitment (..))
import Control.Monad (unless)
import Data.Either (partitionEithers)
import Data.Foldable (toList)
import Data.List (nub)
import Data.Map.Strict qualified as Map
import Data.UUID (UUID)
import Event.Event (Event (..))
import EventType.EventType (EventType (..), Transfer (..))
import Rea.Due (Way (..))
import Rea.Exchange (assignedOf, counted, links, lookupEventType, moved)
import Rea.Problem (Problem (..))
import Rea.Schedule (Row (..), Schedule (..), schedule)
import Rea.State (State (..))

-- | What an agent provides to another one, or receives from it, in one resource type.
data Account = Account
    { partner :: UUID
    , resourceType :: UUID
    , way :: Way
    , promised :: Rational
    -- ^ Every due date between the two, those created by terms included.
    , settled :: Rational
    , unpromised :: Rational
    {- ^ What was handed over that way and answers no promise: a payment in
    excess, whether it was assigned to nothing or to a promise that has
    since become smaller.
    -}
    }
    deriving (Eq, Show)

-- | What of the promises of an account is not settled yet.
remaining :: Account -> Rational
remaining account = account.promised - account.settled

-- | Whether an account still has something to settle, or something handed over beyond any promise.
open :: Account -> Bool
open account = remaining account /= 0 || account.unpromised /= 0

{- | The accounts of an agent with each agent it promised to, was promised by,
or exchanged with. The problems are those of the whole schedule.
-}
statement :: State -> UUID -> ([Problem], [Account])
statement s agent =
    ( nub (book.problems <> failed)
    , [ Account{partner, resourceType, way, promised, settled, unpromised}
      | ((partner, resourceType, way), (promised, settled, unpromised)) <- Map.toList (Map.fromListWith add (due <> over <> concat loose))
      ]
    )
  where
    book = schedule s
    l = links s
    between provider receiver = [(Provides, receiver) | provider == agent] <> [(Receives, provider) | receiver == agent]
    of_ (provider, receiver, resourceType) = [(partner, resourceType, way) | (way, partner) <- between provider receiver]
    due = [(account, (row.amount, row.settled, 0)) | row <- book.rows, account <- of_ (row.provider, row.receiver, row.resourceType)]
    -- the schedule settles a commitment up to what it promises: what fulfils it beyond that answers no promise
    over = [(account, (0, 0, excess)) | Overfulfilled c excess <- book.problems, parties <- take 1 (partiesOf c), account <- of_ parties]
    -- a commitment created by a term is known by its row alone, and one wholly taken by those made within it has no row
    partiesOf c =
        [(row.provider, row.receiver, row.resourceType) | row <- book.rows, row.commitment == c]
            <> [(entered.provider, entered.receiver, counted entered.flow) | entered <- toList (Map.lookup c s.commitments)]
    (failed, loose) = partitionEithers [beyond e | e <- Map.elems s.events, agent `elem` [e.provider, e.receiver]]
    beyond e = do
        kind <- lookupEventType s e.type_
        whole <- moved s e
        let assigned = assignedOf l e
        -- what it settles would then count more than was ever handed over
        unless (assigned <= whole) (Left (NotWhollyAssigned e.uuid whole assigned))
        pure [((partner, counted e.flow, way), (0, 0, whole - assigned)) | handsRights kind.transfers, whole > assigned, (way, partner) <- between e.provider e.receiver]
    add (a, b, c) (d, e, f) = (a + d, b + e, c + f)

-- | A resource that only changes hands is owed to no one: rights are.
handsRights :: Transfer -> Bool
handsRights = \case
    Rights -> True
    RightsBack -> True
    Control -> False
