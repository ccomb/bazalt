{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}

{- | The REA state, rebuilt by folding the journal: the port of the
studio's @State.aggregate@.
-}
module Rea.State (
    State (..),
    Entry (..),
    FieldKey (..),
    ValueKey (..),
    TypeKey (..),
    ScopeKey (..),
    ConfigKey (..),
    LinkKey (..),
    Standing (..),
    ReconciliationKey (..),
    FulfilmentKey (..),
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
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.UUID (UUID)
import Event.Event qualified as Event
import EventType.EventType qualified as EventType
import Group.Group qualified as Group
import GroupType.GroupType qualified as GroupType
import Hierarchy.Type qualified as HType
import Ident.Identifier qualified as Identifier
import Ident.IdentifierType qualified as IdentifierType
import Message (Message, getFlow, payload)
import MessageFlow (MessageFlow (..))
import Payload (Payload (..))
import Process.Process qualified as Process
import Process.Reconcile qualified as Reconcile
import ProcessType.ProcessType qualified as ProcessType
import Rea.Scope (member)
import Rea.State.Types
import Resource.Resource qualified as Resource
import ResourceType.Equivalence qualified as Equivalence
import ResourceType.ResourceType qualified as ResourceType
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
    Processed -> apply (payload m)
    Error _ -> id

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
            s
                { events = Map.delete u s.events
                , fulfilments = Map.filter ((/= u) . (.event)) s.fulfilments
                , reconciliations = Map.filter ((/= u) . (.event)) s.reconciliations
                }
    AddedAgent x -> enter (TType TType.Agent) x.uuid (Just x.type_) . \s -> s{agents = Map.insert x.uuid x s.agents}
    RemovedAgent u -> leave u . \s -> s{agents = Map.delete u s.agents}
    AddedCommitment x -> enter (TType TType.Commitment) x.uuid (Just x.type_) . \s -> s{commitments = Map.insert x.uuid x s.commitments}
    RemovedCommitment u ->
        leave u . \s ->
            s
                { commitments = Map.delete u s.commitments
                , fulfilments = Map.filter ((/= u) . (.commitment)) s.fulfilments
                }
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
    Fulfilled f -> \s -> s{fulfilments = Map.insert (fulfilmentKey f) f s.fulfilments}
    Unfulfilled f -> \s -> s{fulfilments = Map.delete (fulfilmentKey f) s.fulfilments}
    DefinedEquivalence e -> \s -> s{equivalences = Map.insert (equivalenceKey e) e s.equivalences}
    RemovedEquivalence e -> \s -> s{equivalences = Map.delete (equivalenceKey e) s.equivalences}

-- | Note the kind of an item and what is above it.
enter :: Type -> UUID -> Maybe UUID -> State -> State
enter t u above s = s{index = Map.insert u (Entry t above) s.index}

-- | Forget the kind of an item.
leave :: UUID -> State -> State
leave u s = s{index = Map.delete u s.index}

{- | Change every element, then file each one under its new key. When two
elements end up under one key, the last one in the former order stays.
-}
rekey :: (Ord k) => (a -> k) -> (a -> a) -> Map k a -> Map k a
rekey key change = Map.fromList . map ((\x -> (key x, x)) . change) . Map.elems
