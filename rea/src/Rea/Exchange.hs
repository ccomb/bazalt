{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}

{- | What commitments promise, what is promised in return, and what fulfils
them (ADR 0022 and 0026).
-}
module Rea.Exchange (
    Links (..),
    links,
    Return (..),
    known,
    lookupCommitment,
    lookupEvent,
    lookupEventType,
    promised,
    moved,
    counted,
    inReturn,
    returnedBy,
    contractOf,
    concerns,
    partOf,
    FollowUp (..),
    leftToCall,
    leftToFulfil,
    followUp,
    followUps,
    fulfilledOf,
    assignedOf,
    valueOf,
) where

import Commitment.Commitment (Commitment (..))
import Commitment.Fulfilment (Fulfilment (..))
import Contract.Contract (Contract (..))
import Control.Monad (unless)
import Data.Bifunctor (first)
import Data.Containers.ListUtils (nubOrdOn)
import Data.Either (partitionEithers)
import Data.Foldable (traverse_)
import Data.Map.Strict qualified as Map
import Data.Maybe (isNothing, mapMaybe, maybeToList)
import Data.Set qualified as Set
import Data.UUID (UUID)
import Event.Event (Event (..))
import EventType.EventType (EventType)
import Flow (Flow (..))
import Hierarchy.Type qualified as HType
import Rea.Calendar (dayOf)
import Rea.Eval (eval)
import Rea.Problem (Problem (..))
import Rea.State (Backward (..), Entry (..), FulfilmentKey (..), State (..), readBackwards)
import Resource.Resource (Resource (..))
import ResourceType.ResourceType (ResourceType (..))
import Type (Type (..))
import Typed.Type qualified as TType

{- | The links between commitments read backwards, each list in the order of
the identifiers. Nothing is built: each one is looked up in what the state
keeps as the facts arrive.
-}
data Links = Links
    { givenFor :: UUID -> [Commitment]
    -- ^ The commitments that say they are given in return for this one.
    , madeWithin :: UUID -> [Commitment]
    -- ^ The commitments made within this one: the calls on a volume.
    , fulfilling :: UUID -> [Fulfilment]
    -- ^ What fulfils this commitment, entered or created by a term.
    , fulfilledBy :: UUID -> [Fulfilment]
    -- ^ What this event fulfils.
    , fulfilled :: [UUID]
    -- ^ The commitments something fulfils, entered or created by a term.
    }

links :: State -> Links
links s =
    Links
        { givenFor = commitments s.backward.givenFor
        , madeWithin = commitments s.backward.madeWithin
        , fulfilling = \c -> mapMaybe (\e -> Map.lookup (FulfilmentKey e c) s.fulfilments) (readBackwards c s.backward.fulfilling)
        , fulfilledBy = \e -> mapMaybe (\c -> Map.lookup (FulfilmentKey e c) s.fulfilments) (readBackwards e s.backward.fulfilledBy)
        , fulfilled = Map.keys s.backward.fulfilling
        }
  where
    commitments index u = mapMaybe (`Map.lookup` s.commitments) (readBackwards u index)

-- | Say so when the journal holds no item of that kind under that identifier.
known :: State -> Type -> UUID -> Either Problem ()
known s kind u = unless (fmap (.kind) (Map.lookup u s.index) == Just kind) (Left (Missing kind u))

lookupCommitment :: State -> UUID -> Either Problem Commitment
lookupCommitment s u = maybe (Left (Missing (TType TType.Commitment) u)) Right (Map.lookup u s.commitments)

lookupEvent :: State -> UUID -> Either Problem Event
lookupEvent s u = maybe (Left (Missing (TType TType.Event) u)) Right (Map.lookup u s.events)

lookupEventType :: State -> UUID -> Either Problem EventType
lookupEventType s u = maybe (Left (Missing (HType HType.EventType) u)) Right (Map.lookup u s.eventTypes)

-- | The quantity a commitment promises.
promised :: State -> Commitment -> Either Problem Rational
promised s c = first (NoQuantity c.uuid) (eval s (dayOf c.agreed) c.uuid c.qty)

-- | The quantity an event moved.
moved :: State -> Event -> Either Problem Rational
moved s e = first (NoQuantity e.uuid) (eval s (dayOf e.when) e.uuid e.qty)

-- | The resource type a flow is counted in.
counted :: Flow -> UUID
counted = \case
    ResourceFlow resource -> resource.type_
    ResourceTypeFlow resourceType -> resourceType.uuid

-- | What is given in return for a commitment: which commitment, and how much of it.
data Return = Return
    { owed :: Commitment
    , worth :: Rational
    }

{- | What is given in return for a commitment. The pair is read both ways,
whether it is said on one side or on both. A commitment made within another one, with no
return of its own, is worth its part of what is given for the broader one: a
call of 4,500 kg on a volume of 9,000 kg sold 20,700 is worth 10,350.
-}
inReturn :: State -> Links -> Commitment -> Either Problem Return
inReturn s l = go Set.empty
  where
    go seen c
        | c.uuid `Set.member` seen = Left (WithinItself c.uuid)
        | otherwise = do
            named <- traverse (lookupCommitment s) (maybeToList c.inReturnFor)
            case (nubOrdOn (.uuid) (named <> l.givenFor c.uuid), c.within) of
                ([given], _) -> Return given <$> promised s given
                (_ : _ : _, _) -> Left (SeveralReturns c.uuid)
                ([], Nothing) -> Left (NoReturn c.uuid)
                ([], Just broader) -> do
                    volume <- lookupCommitment s broader
                    whole <- go (Set.insert c.uuid seen) volume
                    part <- partOf s volume =<< promised s c
                    pure whole{worth = whole.worth * part}

{- | The commitments that one may be given in return for, as 'inReturn'
reads it: its partner, whichever side says the pair, and what is made within
them, since a call with no return of its own has that of its volume. Some
of these have another return: 'inReturn' tells.
-}
returnedBy :: State -> Links -> Commitment -> [Commitment]
returnedBy s l c = go Set.empty (mapMaybe (`Map.lookup` s.commitments) (maybeToList c.inReturnFor) <> l.givenFor c.uuid)
  where
    go seen = \case
        [] -> []
        p : others
            | p.uuid `Set.member` seen -> go seen others
            | otherwise -> p : go (Set.insert p.uuid seen) (l.madeWithin p.uuid <> others)

-- | The part of a commitment that a quantity of it is.
partOf :: State -> Commitment -> Rational -> Either Problem Rational
partOf s c quantity =
    promised s c >>= \case
        0 -> Left (PromisesNothing c.uuid)
        whole -> Right (quantity / whole)

{- | The contract a commitment is a clause of: its own, or that of the
commitment it is made within.
-}
contractOf :: State -> Commitment -> Either Problem (Maybe Contract)
contractOf s = go Set.empty
  where
    go seen c
        | c.uuid `Set.member` seen = Left (WithinItself c.uuid)
        | otherwise = case (c.contract, c.within) of
            (Just u, _) -> maybe (Left (Missing (TType TType.Contract) u)) (Right . Just) (Map.lookup u s.contracts)
            (Nothing, Just broader) -> lookupCommitment s broader >>= go (Set.insert c.uuid seen)
            (Nothing, Nothing) -> Right Nothing

{- | Whether an item is that agent's to look at: what it provides or
receives, a contract it takes part in, and a contract that promises nothing
yet, which nobody else would be shown.
-}
concerns :: State -> UUID -> UUID -> Bool
concerns s agent = \u -> let sides = sidesOf u in null sides || agent `elem` sides
  where
    sidesOf u = case (Map.lookup u s.events, Map.lookup u s.commitments) of
        (Just e, _) -> [e.provider, e.receiver]
        (Nothing, Just c) -> [c.provider, c.receiver]
        (Nothing, Nothing) -> Map.findWithDefault [] u parties
    parties = Map.fromListWith (<>) [(contract.uuid, [c.provider, c.receiver]) | c <- Map.elems s.commitments, Right (Just contract) <- [contractOf s c]]

-- | Where a commitment stands: what it promises, what was called on it and what was fulfilled.
data FollowUp = FollowUp
    { promise :: Rational
    , called :: Rational
    -- ^ The commitments made within it: the calls on a volume.
    , fulfilled :: Rational
    -- ^ What fulfils it, and what fulfils the commitments made within it.
    }
    deriving (Eq, Show)

-- | What of a promise no call was made on yet, and what of it is not fulfilled yet.
leftToCall, leftToFulfil :: FollowUp -> Rational
leftToCall follow = follow.promise - follow.called
leftToFulfil follow = follow.promise - follow.fulfilled

followUp :: State -> Links -> Commitment -> Either Problem FollowUp
followUp s l = go Set.empty
  where
    go seen c
        | c.uuid `Set.member` seen = Left (WithinItself c.uuid)
        | otherwise = do
            promise <- promised s c
            own <- fulfilledOf s l c.uuid
            calls <- traverse (go (Set.insert c.uuid seen)) (l.madeWithin c.uuid)
            pure FollowUp{promise, called = sum (map (.promise) calls), fulfilled = own + sum (map (.fulfilled) calls)}

{- | Where every commitment entered on its own stands, each with the contract
it is a clause of, and apart those that cannot be followed, each with what
is missing. A commitment made within another is not listed: it is a call,
counted in the one it is made within. One made within a commitment the
journal does not hold stands on its own, and one made within itself is
named. With an agent, only the commitments that it provides or receives, or
that hold a call it does; with a contract, only those that are a clause of
it or hold a call that is.
-}
followUps :: State -> Maybe UUID -> Maybe UUID -> Either Problem ([(Commitment, Problem)], [(Commitment, Maybe Contract, FollowUp)])
followUps s agent contract = do
    traverse_ (known s (TType TType.Agent)) agent
    traverse_ (known s (TType TType.Contract)) contract
    pure (partitionEithers [first (c,) (follow c) | c <- Map.elems s.commitments, looped c || alone c, any concerned (c : if looped c then [] else below c)])
  where
    l = links s
    broader c = c.within >>= (`Map.lookup` s.commitments)
    alone = isNothing . broader
    looped = go Set.empty
      where
        go seen c = c.uuid `Set.member` seen || maybe False (go (Set.insert c.uuid seen)) (broader c)
    below c = concatMap (\call -> call : below call) (l.madeWithin c.uuid)
    concerned c = all (`elem` [c.provider, c.receiver]) agent && all (\u -> (fmap (.uuid) <$> contractOf s c) == Right (Just u)) contract
    follow c
        | looped c = Left (WithinItself c.uuid)
        | otherwise = (c,,) <$> contractOf s c <*> followUp s l c

-- | What was fulfilled of a commitment, each fulfilment by an event of the journal.
fulfilledOf :: State -> Links -> UUID -> Either Problem Rational
fulfilledOf s l u = sum <$> traverse (\f -> f.qty <$ lookupEvent s f.event) (l.fulfilling u)

-- | How much of what an event moved fulfils commitments.
assignedOf :: Links -> Event -> Rational
assignedOf l e = sum (map (.qty) (l.fulfilledBy e.uuid))

{- | What an event is worth, before any addition to the price: what is
promised in return for the part it fulfils of each commitment, counted in
the resource type of that return. An event that fulfils commitments for
another quantity than the one it moved has no worth as a whole: nothing says
what the rest is worth.
-}
valueOf :: State -> Links -> Event -> Either Problem [(UUID, Rational)]
valueOf s l e = case l.fulfilledBy e.uuid of
    [] -> Left (NoValue e.uuid)
    fulfilments -> do
        whole <- moved s e
        let assigned = assignedOf l e
        unless (assigned == whole) (Left (NotWhollyAssigned e.uuid whole assigned))
        traverse part fulfilments
  where
    part f = do
        c <- lookupCommitment s f.commitment
        back <- inReturn s l c
        share <- partOf s c f.qty
        pure (counted back.owed.flow, back.worth * share)
