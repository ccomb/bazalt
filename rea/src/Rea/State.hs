{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}

{- | The REA state, rebuilt by folding the journal: the port of the
studio's @State.aggregate@.
-}
module Rea.State (
    State (..),
    Entry (..),
    Entered (..),
    FieldKey (..),
    ValueKey (..),
    TypeKey (..),
    ScopeKey (..),
    ConfigKey (..),
    LinkKey (..),
    Standing (..),
    ReconciliationKey (..),
    FulfilmentKey (..),
    Backward (..),
    readBackwards,
    applyAs,
    named,
    EquivalenceKey (..),
    empty,
    apply,
    record,
    replay,
    identifierKey,
    valueKey,
    identifierTypeKey,
    valueTypeKey,
    configKey,
    linkKey,
    reconciliationKey,
    fulfilmentKey,
    equivalenceKey,
    scopeKey,
) where

import Agent.Agent qualified as Agent
import AgentType.AgentType qualified as AgentType
import Commitment.Commitment qualified as Commitment
import Commitment.Fulfilment qualified as Fulfilment
import CommitmentType.CommitmentType qualified as CommitmentType
import Contract.Contract qualified as Contract
import ContractType.ContractType qualified as ContractType
import Data.Data (Data, cast, gmapQ)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (maybeToList)
import Data.Set (Set)
import Data.Set qualified as Set
import Data.UUID (UUID)
import Event.Event qualified as Event
import EventType.EventType qualified as EventType
import Group.Group qualified as Group
import GroupType.GroupType qualified as GroupType
import Hierarchy.Type qualified as HType
import Ident.Identifier qualified as Identifier
import Ident.IdentifierType qualified as IdentifierType
import Message (Message, getFlow, metadata, payload)
import MessageFlow (MessageFlow (..))
import Metadata (Metadata (author, status, when))
import Payload (Payload (..))
import Process.Process qualified as Process
import Process.Reconcile qualified as Reconcile
import ProcessType.ProcessType qualified as ProcessType
import Rea.Scope (member)
import Rea.State.Types
import Resource.Resource qualified as Resource
import ResourceType.Equivalence qualified as Equivalence
import ResourceType.ResourceType qualified as ResourceType
import Status (Born, Mark (..), Status (..))
import Status qualified
import Type (Type (..))
import Typed.Type qualified as TType
import Value.Value qualified as Value
import Value.ValueType qualified as ValueType

{- | The state the journal describes: its facts in force, in the order they
were written.
-}
replay :: [Message] -> State
replay = foldl' (flip record) empty

{- | What one message changes: its fact if it is in force, nothing
otherwise. A @Requested@ message still waits for its answer and an @Error@
one was refused, so neither counts.
-}
record :: Message -> State -> State
record m = case getFlow m of
    Requested -> id
    Processed -> let from = metadata m in applyAs (Entered from.author from.when) from.status (payload m)
    Error _ -> id

{- | What one fact changes when its message gives a status (ADR 0035): the
event, the commitment or the contract it enters or changes takes that status,
and who wrote it is kept. The answer of a person holds for what they saw: an
item written again otherwise takes the status of the message that writes it,
unless that would change whether it counts, which only a person does.
-}
applyAs :: Entered -> Maybe Born -> Payload -> State -> State
applyAs entered = maybe apply $ \born fact s ->
    let after = apply fact s
        written = Set.filter (writtenBetween s after) (named fact)
        standing u = case Map.lookup u s.statuses of
            held | u `Map.notMember` s.index || Status.counts (Born born) == maybe True Status.counts held -> Just (Born born)
            held -> held
        given = Map.mapMaybe id (Map.fromSet standing written)
     in after{statuses = given <> after.statuses, entered = (entered <$ given) <> after.entered}

-- | Whether an item that can have a status, an event, a commitment or a contract, is in the second state and is not the same in the first.
writtenBetween :: State -> State -> UUID -> Bool
writtenBetween before after u = differs (.events) || differs (.commitments) || differs (.contracts)
  where
    differs :: (Eq a) => (State -> Map UUID a) -> Bool
    differs kept = any ((/= Map.lookup u (kept before)) . Just) (Map.lookup u (kept after))

-- | Every identifier a fact holds: the items it names.
named :: Payload -> Set UUID
named = Set.fromList . identifiers
  where
    identifiers :: (Data a) => a -> [UUID]
    identifiers x = maybe (concat (gmapQ identifiers x)) pure (cast x)

-- | What one fact changes.
apply :: Payload -> State -> State
apply = \case
    InitiatedConnection _ -> id
    AddedResourceType x -> enter (HType HType.ResourceType) x.uuid x.parent . \s -> s{resourceTypes = Map.insert x.uuid x s.resourceTypes}
    RemovedResourceType u ->
        leave u . \s ->
            s
                { resourceTypes = Map.delete u s.resourceTypes
                , equivalences = Map.filter (\e -> e.from /= u && e.to /= u) s.equivalences
                }
    AddedEventType x -> enter (HType HType.EventType) x.uuid x.parent . \s -> s{eventTypes = Map.insert x.uuid x s.eventTypes}
    RemovedEventType u -> leave u . \s -> s{eventTypes = Map.delete u s.eventTypes}
    AddedAgentType x -> enter (HType HType.AgentType) x.uuid x.parent . \s -> s{agentTypes = Map.insert x.uuid x s.agentTypes}
    RemovedAgentType u -> leave u . \s -> s{agentTypes = Map.delete u s.agentTypes}
    AddedCommitmentType x -> enter (HType HType.CommitmentType) x.uuid x.parent . \s -> s{commitmentTypes = Map.insert x.uuid x s.commitmentTypes}
    RemovedCommitmentType u -> leave u . \s -> s{commitmentTypes = Map.delete u s.commitmentTypes}
    AddedContractType x -> enter (HType HType.ContractType) x.uuid x.parent . \s -> s{contractTypes = Map.insert x.uuid x s.contractTypes}
    RemovedContractType u -> leave u . \s -> s{contractTypes = Map.delete u s.contractTypes}
    AddedProcessType x -> enter (HType HType.ProcessType) x.uuid x.parent . \s -> s{processTypes = Map.insert x.uuid x s.processTypes}
    RemovedProcessType u -> leave u . \s -> s{processTypes = Map.delete u s.processTypes}
    AddedGroupType x -> enter (HType HType.GroupType) x.uuid x.parent . \s -> s{groupTypes = Map.insert x.uuid x s.groupTypes}
    RemovedGroupType u -> leave u . \s -> s{groupTypes = Map.delete u s.groupTypes}
    AddedResource x -> enter (TType TType.Resource) x.uuid (Just x.type_) . \s -> s{resources = Map.insert x.uuid x s.resources}
    RemovedResource u -> leave u . \s -> s{resources = Map.delete u s.resources}
    AddedEvent x -> enter (TType TType.Event) x.uuid (Just x.type_) . \s -> s{events = Map.insert x.uuid x s.events}
    RemovedEvent u ->
        leave u . \s ->
            (foldr (unfulfil . FulfilmentKey u) s (readBackwards u s.backward.fulfilledBy))
                { events = Map.delete u s.events
                , reconciliations = Map.filter ((/= u) . (.event)) s.reconciliations
                }
    AddedAgent x -> enter (TType TType.Agent) x.uuid (Just x.type_) . \s -> s{agents = Map.insert x.uuid x s.agents}
    RemovedAgent u -> leave u . \s -> s{agents = Map.delete u s.agents}
    -- a commitment entered again takes the place of its former self: what the former named is forgotten first
    AddedCommitment x -> enter (TType TType.Commitment) x.uuid (Just x.type_) . (\s -> naming link x s{commitments = Map.insert x.uuid x s.commitments}) . forget x.uuid
    RemovedCommitment u ->
        leave u . \s ->
            let without = forget u (foldr (\e -> unfulfil (FulfilmentKey e u)) s (readBackwards u s.backward.fulfilling))
             in without{commitments = Map.delete u without.commitments}
    AddedContract x -> enter (TType TType.Contract) x.uuid (Just x.type_) . \s -> s{contracts = Map.insert x.uuid x s.contracts}
    RemovedContract u -> leave u . \s -> s{contracts = Map.delete u s.contracts}
    AddedProcess x -> enter (TType TType.Process) x.uuid (Just x.type_) . \s -> s{processes = Map.insert x.uuid x s.processes}
    RemovedProcess u ->
        leave u . \s ->
            s
                { processes = Map.delete u s.processes
                , reconciliations = Map.filter ((/= u) . (.process)) s.reconciliations
                }
    DefinedGroup x -> enter (TType TType.Group) x.uuid (Just x.type_) . \s -> s{groups = Map.insert x.uuid x s.groups}
    RemovedGroup u -> leave u . \s -> s{groups = Map.delete u s.groups}
    AddedIdentifierType it -> \s -> s{identifierTypes = Map.insert (identifierTypeKey it) it s.identifierTypes}
    ChangedIdentifierType old new -> \s ->
        -- an identifier follows the new name when it bore the old one and its item is in the new scope
        let rename i
                | i.name == old.name && member s i.what i.for new.scope = i{Identifier.name = new.name}
                | otherwise = i
         in s
                { identifierTypes = Map.insert (identifierTypeKey new) new (Map.delete (identifierTypeKey old) s.identifierTypes)
                , identifiers = rekey identifierKey rename s.identifiers
                }
    RemovedIdentifierType it -> \s ->
        s
            { identifierTypes = Map.delete (identifierTypeKey it) s.identifierTypes
            , identifiers = Map.filter (\i -> i.name /= it.name || not (member s i.what i.for it.scope)) s.identifiers
            }
    AddedIdentifier i -> \s -> s{identifiers = Map.insert (identifierKey i) i s.identifiers}
    AddedValueType vt -> \s -> s{valueTypes = Map.insert (valueTypeKey vt) vt s.valueTypes}
    ChangedValueType old new -> \s ->
        -- a value follows the new name on the same condition
        let rename v
                | v.name == old.name && member s v.what v.for new.scope = v{Value.name = new.name}
                | otherwise = v
         in s
                { valueTypes = Map.insert (valueTypeKey new) new (Map.delete (valueTypeKey old) s.valueTypes)
                , values = rekey valueKey rename s.values
                }
    RemovedValueType vt -> \s ->
        s
            { valueTypes = Map.delete (valueTypeKey vt) s.valueTypes
            , values = Map.filter (\v -> v.name /= vt.name || not (member s v.what v.for vt.scope)) s.values
            }
    AddedValue v -> \s -> s{values = Map.insert (valueKey v) v s.values}
    Configured c -> \s -> s{configs = Map.insert (configKey c) c s.configs}
    Unconfigured c -> \s -> s{configs = Map.delete (configKey c) s.configs}
    Grouped l -> \s -> s{grouped = Map.insert (linkKey l) In s.grouped}
    Ungrouped l -> \s -> s{grouped = Map.insert (linkKey l) Out s.grouped}
    Reconciled r -> \s -> s{reconciliations = Map.insert (reconciliationKey r) r s.reconciliations}
    Unreconciled r -> \s -> s{reconciliations = Map.delete (reconciliationKey r) s.reconciliations}
    Fulfilled f -> \s ->
        s
            { fulfilments = Map.insert (fulfilmentKey f) f s.fulfilments
            , backward = s.backward{fulfilling = link f.commitment f.event s.backward.fulfilling, fulfilledBy = link f.event f.commitment s.backward.fulfilledBy}
            }
    Unfulfilled f -> unfulfil (fulfilmentKey f)
    DefinedEquivalence e -> \s -> s{equivalences = Map.insert (equivalenceKey e) e s.equivalences}
    RemovedEquivalence e -> \s -> s{equivalences = Map.delete (equivalenceKey e) s.equivalences}
    Marked x -> \s -> s{statuses = Map.insert x.item (Answered x.status) s.statuses}

-- | Take one fulfilment out, and what is read backwards from it.
unfulfil :: FulfilmentKey -> State -> State
unfulfil key@(FulfilmentKey event commitment) s =
    s
        { fulfilments = Map.delete key s.fulfilments
        , backward = s.backward{fulfilling = unlink commitment event s.backward.fulfilling, fulfilledBy = unlink event commitment s.backward.fulfilledBy}
        }

-- | Forget what the commitment under that identifier names, when the state holds one.
forget :: UUID -> State -> State
forget u s = maybe s (\former -> naming unlink former s) (Map.lookup u s.commitments)

-- | Note, or forget, the commitments a commitment names: the one it is given in return for and the one it is made within.
naming :: (UUID -> UUID -> Map UUID (Set UUID) -> Map UUID (Set UUID)) -> Commitment.Commitment -> State -> State
naming change c s =
    s
        { backward =
            s.backward
                { givenFor = foldr (`change` c.uuid) s.backward.givenFor (maybeToList c.inReturnFor)
                , madeWithin = foldr (`change` c.uuid) s.backward.madeWithin (maybeToList c.within)
                }
        }

-- | The identifiers read backwards from one.
readBackwards :: UUID -> Map UUID (Set UUID) -> [UUID]
readBackwards = (foldMap Set.toList .) . Map.lookup

link :: UUID -> UUID -> Map UUID (Set UUID) -> Map UUID (Set UUID)
link from = Map.insertWith Set.union from . Set.singleton

-- | Nothing is kept under an identifier that nothing names any more.
unlink :: UUID -> UUID -> Map UUID (Set UUID) -> Map UUID (Set UUID)
unlink from to = Map.update ((\left -> if Set.null left then Nothing else Just left) . Set.delete to) from

-- | Note the kind of an item and what is above it.
enter :: Type -> UUID -> Maybe UUID -> State -> State
enter t u above s = s{index = Map.insert u (Entry t above) s.index}

-- | Forget the kind of an item.
leave :: UUID -> State -> State
leave u s = s{index = Map.delete u s.index, statuses = Map.delete u s.statuses, entered = Map.delete u s.entered}

{- | Change every element, then file each one under its new key. When two
elements end up under one key, the last one in the former order stays.
-}
rekey :: (Ord k) => (a -> k) -> (a -> a) -> Map k a -> Map k a
rekey key change = Map.fromList . map ((\x -> (key x, x)) . change) . Map.elems
