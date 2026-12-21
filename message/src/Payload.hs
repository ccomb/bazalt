{- | What a message carries. A payload can carry a 'Connection', which
announces a 'Role', which lists 'PayloadKind's, which name the constructors
of 'Payload': the four types refer to one another, so they share a module.
-}
module Payload (
    Payload (..),
    Connection (..),
    Role (..),
    PayloadKind,
    kindOf,
    allKinds,
    factKinds,
    announced,
) where

import Agent.Agent (Agent)
import AgentType.AgentType (AgentType)
import Commitment.Commitment (Commitment)
import Commitment.Fulfilment (Fulfilment)
import CommitmentType.CommitmentType (CommitmentType)
import Configuration (Configuration)
import Contract.Contract (Contract)
import ContractType.ContractType (ContractType)
import Data.Aeson (FromJSON (..), ToJSON (..), genericParseJSON, genericToJSON, withText)
import Data.Data (Data, cast, dataTypeConstrs, dataTypeOf, gmapQ, showConstr, toConstr)
import Data.Foldable (asum)
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Clock.POSIX (POSIXTime)
import Data.UUID (UUID)
import Event.Event (Event)
import EventType.EventType (EventType)
import GHC.Generics (Generic)
import Group.Group (Group)
import Group.Link as GroupLink (Link)
import GroupType.GroupType (GroupType)
import Ident.Identifier (Identifier)
import Ident.IdentifierType (IdentifierType)
import Json (payloadOptions, taggedOptions)
import MessageId (MessageId)
import Process.Process (Process)
import Process.Reconcile (Reconciliation)
import ProcessType.ProcessType (ProcessType)
import Resource.Resource (Resource)
import ResourceType.Equivalence (Equivalence)
import ResourceType.ResourceType (ResourceType)
import Status (Mark)
import Value.Value (Value)
import Value.ValueType (ValueType)

data Payload
    = InitiatedConnection Connection
    | AddedResourceType ResourceType
    | RemovedResourceType UUID
    | AddedEventType EventType
    | RemovedEventType UUID
    | AddedAgentType AgentType
    | RemovedAgentType UUID
    | AddedCommitmentType CommitmentType
    | RemovedCommitmentType UUID
    | AddedContractType ContractType
    | RemovedContractType UUID
    | AddedProcessType ProcessType
    | RemovedProcessType UUID
    | AddedResource Resource
    | RemovedResource UUID
    | AddedEvent Event
    | RemovedEvent UUID
    | AddedAgent Agent
    | RemovedAgent UUID
    | AddedCommitment Commitment
    | RemovedCommitment UUID
    | AddedContract Contract
    | RemovedContract UUID
    | AddedProcess Process
    | RemovedProcess UUID
    | AddedIdentifierType IdentifierType
    | ChangedIdentifierType {old :: IdentifierType, new :: IdentifierType}
    | RemovedIdentifierType IdentifierType
    | AddedIdentifier Identifier
    | AddedValueType ValueType
    | ChangedValueType ValueType ValueType
    | RemovedValueType ValueType
    | AddedValue Value
    | Configured Configuration
    | Unconfigured Configuration
    | AddedGroupType GroupType
    | RemovedGroupType UUID
    | DefinedGroup Group
    | RemovedGroup UUID
    | Grouped GroupLink.Link
    | Ungrouped GroupLink.Link
    | Reconciled Reconciliation
    | Unreconciled Reconciliation
    | Fulfilled Fulfilment
    | Unfulfilled Fulfilment
    | DefinedEquivalence Equivalence
    | RemovedEquivalence Equivalence
    | Marked Mark
    deriving (Generic, Data, Show, Eq, Ord)

instance FromJSON Payload where
    parseJSON = genericParseJSON payloadOptions

instance ToJSON Payload where
    toJSON = genericToJSON payloadOptions

{- | What a service or an interface says when it connects: the messages it
already holds, and its role.
-}
data Connection = Connection
    { lastMessageTime :: POSIXTime
    , uuids :: Set MessageId
    , role :: Role
    }
    deriving (Generic, Data, Show, Eq, Ord)

instance FromJSON Connection where
    parseJSON = genericParseJSON taggedOptions

instance ToJSON Connection where
    toJSON = genericToJSON taggedOptions

-- | What a connection is for the store, which routes messages accordingly.
data Role
    = -- | A place where facts are entered and shown: it receives every message.
      Interface
    | {- | A capability: it receives the @Requested@ messages of the kinds it
      handles, and answers each with @Processed@ or @Error@ and its reason.
      -}
      Processor (Set PayloadKind)
    deriving (Generic, Data, Show, Eq, Ord)

instance FromJSON Role where
    parseJSON = genericParseJSON taggedOptions

instance ToJSON Role where
    toJSON = genericToJSON taggedOptions

{- | The name of a constructor of 'Payload'. A kind only comes from 'kindOf'
or 'allKinds', so one that names no payload cannot exist.
-}
newtype PayloadKind = PayloadKind Text
    deriving (Data, Show, Eq, Ord)

instance FromJSON PayloadKind where
    parseJSON = withText "PayloadKind" $ \name ->
        if PayloadKind name `Set.member` allKinds
            then pure (PayloadKind name)
            else fail $ "not a kind of payload: " <> T.unpack name

instance ToJSON PayloadKind where
    toJSON (PayloadKind name) = toJSON name

kindOf :: Payload -> PayloadKind
kindOf = PayloadKind . T.pack . showConstr . toConstr

allKinds :: Set PayloadKind
allKinds = Set.fromList $ PayloadKind . T.pack . showConstr <$> dataTypeConstrs (dataTypeOf handshake)

{- | The kinds of fact a journal holds: every kind but the handshake, which
the store answers itself.
-}
factKinds :: Set PayloadKind
factKinds = Set.delete (kindOf handshake) allKinds

{- | A payload standing for its constructor and its type: what it holds is
never read.
-}
handshake :: Payload
handshake = InitiatedConnection Connection{lastMessageTime = 0, uuids = Set.empty, role = Interface}

-- | The connection a payload announces, when it is the handshake.
announced :: Payload -> Maybe Connection
announced = asum . gmapQ cast
