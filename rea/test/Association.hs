{-# LANGUAGE DisambiguateRecordFields #-}
{-# LANGUAGE OverloadedStrings #-}

{- | An invented members' association, written as a journal: who its
members are, how its membership fee is computed, and one membership.
-}
module Association where

import Agent.Agent (Agent (Agent))
import AgentType.AgentType (AgentType (AgentType))
import Configuration (Configuration (..))
import Configuration.Zone (Zone (..))
import Configuration.Zone.Fragment qualified as Zone
import Data.Text (Text)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Data.Word (Word32)
import Event.Event (Event (..))
import EventType.EventType (EventType (..), Transfer (Rights))
import Expression (Expression (..))
import Expression.Binary qualified as B
import Expression.Deeplink (DeepLink (..))
import Expression.HardLink (AgentLink (AgentGroup), EventLink (EventReceiver), HardLink (AgentLink, EventLink))
import Expression.Observable (Observable (..))
import Flow (Flow (..))
import Group.Group (Group (Group))
import Group.Link qualified as GroupLink
import GroupType.GroupType (GroupType (GroupType))
import Hierarchy.Type qualified as HType
import Ident.Fragment qualified as Ident
import Ident.Identifier (Identifier (Identifier))
import Ident.IdentifierType (IdentifierType (IdentifierType))
import Message (Message (Message))
import MessageFlow (MessageFlow (..))
import Metadata (Metadata (Metadata))
import Payload (Payload (..))
import Rea.State (State, replay)
import ResourceType.ResourceType (ResourceType (ResourceType))
import Scope (Scope (..))
import Tree (TreeType (Flat))
import Type (Type (..))
import Typed.Type qualified as TType
import Value.Value (Value (Value))
import Value.ValueType (ValueType (ValueType))

nth :: Word32 -> UUID
nth = UUID.fromWords 0 0 0

-- Agent types: a volunteer is a person.
person, volunteer, associationType :: UUID
person = nth 1
volunteer = nth 2
associationType = nth 3

-- Agents.
alix, hillWalkers :: UUID
alix = nth 10
hillWalkers = nth 11

-- Group types and groups: the fee depends on the working time and on the pay step.
employmentType, step, partTime, fullTime, step3 :: UUID
employmentType = nth 20
step = nth 21
partTime = nth 22
fullTime = nth 23
step3 = nth 24

-- Resource types, the event type of a membership, and one membership.
euro, membership, membershipEvents, alixMembership :: UUID
euro = nth 30
membership = nth 31
membershipEvents = nth 40
alixMembership = nth 41

agents, groups, events, agentTypes, groupTypes, resourceTypes, eventTypes :: Type
agents = TType TType.Agent
groups = TType TType.Group
events = TType TType.Event
agentTypes = HType HType.AgentType
groupTypes = HType HType.GroupType
resourceTypes = HType HType.ResourceType
eventTypes = HType HType.EventType

-- | The value of that name on the group of that type the receiver of the event is in.
ofReceiverGroup :: UUID -> Text -> Expression
ofReceiverGroup groupType name =
    Leaf . ObsLink . Link (EventLink EventReceiver) . Link (AgentLink AgentGroup) $
        EndPoint (HasUserType groups groupType) name

-- | The fee of a membership: the rate of the working time times the index of the step.
fee :: Expression
fee = Binary B.Multiply (ofReceiverGroup employmentType "Rate") (ofReceiverGroup step "Index")

named :: Type -> UUID -> Text -> Payload
named t u name = AddedIdentifier (Identifier t u "Name" [Ident.Free name])

membershipFlow :: Flow
membershipFlow = ResourceTypeFlow (ResourceType HType.ResourceType membership Nothing)

journal :: [Payload]
journal =
    -- every kind of type, the agents and the groups have a name, shown on their card
    [AddedIdentifierType (IdentifierType "Name" [Ident.Free ""] (HasType t) True True) | t <- namedKinds]
        <> [Configured (ZoneDisplay SmallcardZone [Zone.IdentifierName "Name"] (HasType t)) | t <- namedKinds]
        <> [ AddedAgentType (AgentType HType.AgentType person Nothing)
           , named agentTypes person "Person"
           , AddedAgentType (AgentType HType.AgentType volunteer (Just person))
           , named agentTypes volunteer "Volunteer"
           , AddedAgentType (AgentType HType.AgentType associationType Nothing)
           , named agentTypes associationType "Association"
           , AddedAgent (Agent TType.Agent hillWalkers associationType)
           , named agents hillWalkers "Hill Walkers"
           , AddedAgent (Agent TType.Agent alix person)
           , named agents alix "Alix"
           , -- the groups that set the fee, each with its figure
             AddedGroupType (GroupType HType.GroupType employmentType Nothing True Flat)
           , named groupTypes employmentType "Employment type"
           , AddedGroupType (GroupType HType.GroupType step Nothing True Flat)
           , named groupTypes step "Step"
           , AddedValueType (ValueType "Rate" (Leaf (Variable "Rate" "")) (HasUserType groups employmentType) True)
           , AddedValueType (ValueType "Index" (Leaf (Variable "Index" "")) (HasUserType groups step) True)
           , DefinedGroup (Group TType.Group partTime employmentType Nothing (HasType agents))
           , named groups partTime "Part-time"
           , AddedValue (Value groups partTime "Rate" (Leaf (Variable "Rate" "0.4")) 0)
           , DefinedGroup (Group TType.Group fullTime employmentType Nothing (HasType agents))
           , named groups fullTime "Full-time"
           , AddedValue (Value groups fullTime "Rate" (Leaf (Variable "Rate" "1")) 0)
           , DefinedGroup (Group TType.Group step3 step Nothing (HasType agents))
           , named groups step3 "Step 3"
           , AddedValue (Value groups step3 "Index" (Leaf (Variable "Index" "600")) 0)
           , Grouped (GroupLink.Link agents alix partTime 0)
           , Grouped (GroupLink.Link agents alix step3 0)
           , -- what is exchanged, and the membership itself
             AddedResourceType (ResourceType HType.ResourceType euro Nothing)
           , named resourceTypes euro "Euro"
           , AddedResourceType (ResourceType HType.ResourceType membership Nothing)
           , named resourceTypes membership "Membership"
           , AddedEventType
                EventType
                    { what = HType.EventType
                    , uuid = membershipEvents
                    , parent = Nothing
                    , providers = HasUserType agents associationType
                    , receivers = HasUserType agents person
                    , resources = IsItem resourceTypes membership
                    , createResource = False
                    , qty = Leaf (Constant "1")
                    , transfers = Rights
                    }
           , named eventTypes membershipEvents "Membership"
           , AddedValueType (ValueType "Fee" fee (HasUserType events membershipEvents) True)
           , Configured (ZoneDisplay SmallcardZone [Zone.Flow, Zone.Fixed " of ", Zone.Receiver, Zone.Fixed " to ", Zone.Provider] (HasUserType events membershipEvents))
           , AddedEvent
                Event
                    { what = TType.Event
                    , uuid = alixMembership
                    , when = 0
                    , qty = Leaf (Constant "1")
                    , type_ = membershipEvents
                    , provider = hillWalkers
                    , receiver = alix
                    , flow = membershipFlow
                    }
           , AddedValue (Value events alixMembership "Fee" fee 0)
           ]
  where
    namedKinds = map HType [minBound ..] <> [agents, groups]

-- | A message as the journal holds it once answered.
processed :: Payload -> Message
processed = flowing Processed

flowing :: MessageFlow -> Payload -> Message
flowing flow' = Message (Metadata UUID.nil 0 [] flow' Nothing Nothing)

-- | The state after the journal, and after more facts.
association :: State
association = after []

after :: [Payload] -> State
after more = replay (map processed (journal <> more))
