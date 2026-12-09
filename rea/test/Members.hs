{-# LANGUAGE DisambiguateRecordFields #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The invented members' association of @docs/cases/members-association.md@,
written as a journal: same names, same dates, same figures.
-}
module Members (module Members, day) where

import Agent.Agent (Agent (Agent))
import AgentType.AgentType (AgentType (AgentType))
import Association (processed)
import Commitment.Commitment (Commitment (..))
import CommitmentType.CommitmentType (CommitmentType (CommitmentType))
import Contract.Contract (Contract (Contract))
import ContractType.ContractType (ContractType (ContractType))
import ContractType.Term (Reach (OwnContracts))
import Data.Text (Text)
import Data.UUID (UUID)
import EventType.EventType (EventType (..), Transfer (Rights))
import Expression (Expression (..))
import Expression.Binary qualified as B
import Expression.Deeplink (DeepLink (..))
import Expression.HardLink (AgentLink (AgentGroup), CommitmentLink (CommitmentProvider), HardLink (AgentLink, CommitmentLink))
import Expression.Observable (Observable (..))
import Flow (Flow)
import Group.Group (Group (Group))
import Group.Link qualified as GroupLink
import GroupType.GroupType (GroupType (GroupType))
import Hierarchy.Type qualified as HType
import Importer (day, exchange, fulfils, happened, instant, nth, of_, quantity)
import Payload (Payload (..))
import Rea.State (State, replay)
import ResourceType.ResourceType (ResourceType (ResourceType))
import Scope (Scope (..))
import Tree (TreeType (Flat))
import Type (Type (..))
import Typed.Type qualified as TType
import Value.Value (Value (Value))
import Value.ValueType (ValueType (ValueType))

agents, groups, resourceTypes :: Type
agents = TType TType.Agent
groups = TType TType.Group
resourceTypes = HType HType.ResourceType

-- Agent types: only a person can be granted a membership.
person, associationType :: UUID
person = nth 1
associationType = nth 2

people, associations :: Scope
people = HasUserType agents person
associations = HasUserType agents associationType

-- Who: Les Jardiniers du Canal and its members, Ada, Blaise and Chloé.
jardiniers, ada, blaise, chloe :: UUID
jardiniers = nth 10
ada = nth 11
blaise = nth 12
chloe = nth 13

-- What the fee depends on: the step of a member, which carries an index, and the employment type, which carries a rate.
step, employmentType, step7, step4, fullTime, partTime :: UUID
step = nth 20
employmentType = nth 21
step7 = nth 22
step4 = nth 23
fullTime = nth 24
partTime = nth 25

-- What is counted.
euro, membership :: UUID
euro = nth 30
membership = nth 31

membershipGranted, payment :: UUID
membershipGranted = nth 40
payment = nth 41

membershipPromised, feeOwed :: UUID
membershipPromised = nth 50
feeOwed = nth 51

-- The memberships are agreed under no particular terms.
membershipTerms :: UUID
membershipTerms = nth 60

adaAgreement, blaiseAgreement, chloeAgreement :: UUID
adaAgreement = nth 70
blaiseAgreement = nth 71
chloeAgreement = nth 72

-- Commitments: the membership of 2026 promised to each member, and the fee owed in return.
adaMembership, adaFee, blaiseMembership, blaiseFee, chloeMembership, chloeFee :: UUID
adaMembership = nth 100
adaFee = nth 101
blaiseMembership = nth 102
blaiseFee = nth 103
chloeMembership = nth 104
chloeFee = nth 105

-- Events.
adaGranted, blaiseGranted, chloeGranted, adaPaid1, adaPaid2, blaisePaid :: UUID
adaGranted = nth 200
blaiseGranted = nth 201
chloeGranted = nth 202
adaPaid1 = nth 203
adaPaid2 = nth 204
blaisePaid = nth 205

-- | The value of that name on the group of that type the provider of the commitment is in.
ofProviderGroup :: UUID -> Text -> Expression
ofProviderGroup groupType name =
    Leaf . ObsLink . Link (CommitmentLink CommitmentProvider) . Link (AgentLink AgentGroup) $
        EndPoint (HasUserType groups groupType) name

-- | The fee a member owes: the index of the member's step times the rate of the member's employment type.
fee :: Expression
fee = Binary B.Multiply (ofProviderGroup step "Index") (ofProviderGroup employmentType "Rate")

-- | The figure a group carries under that name.
figure :: UUID -> Text -> Text -> Payload
figure group name typed = AddedValue (Value groups group name (Leaf (Variable name typed)))

-- | A type of events that hand over the rights on one resource type.
eventType :: UUID -> (Scope, Scope) -> UUID -> Payload
eventType u (providers, receivers) counted =
    AddedEventType
        EventType
            { what = HType.EventType
            , uuid = u
            , parent = Nothing
            , providers
            , receivers
            , resources = IsItem resourceTypes counted
            , createResource = False
            , qty = quantity "1"
            , transfers = Rights
            }

{- | A commitment agreed on 5 January, the day the memberships are granted.
The case gives no due date for the fee: every commitment here falls due on
that same day, so that the journal holds no date the case does not give.
-}
promise :: UUID -> UUID -> (UUID, UUID) -> Expression -> Flow -> Commitment
promise u kind (provider, receiver) qty flow =
    Commitment
        { what = TType.Commitment
        , uuid = u
        , when = instant 1 5
        , agreed = instant 1 5
        , qty
        , type_ = kind
        , provider
        , receiver
        , flow
        , contract = Nothing
        , inReturnFor = Nothing
        , within = Nothing
        }

configuration :: [Payload]
configuration =
    [AddedAgentType (AgentType HType.AgentType u Nothing) | u <- [person, associationType]]
        <> [AddedAgent (Agent TType.Agent jardiniers associationType)]
        <> [AddedAgent (Agent TType.Agent u person) | u <- [ada, blaise, chloe]]
        <> [AddedGroupType (GroupType HType.GroupType u Nothing True Flat) | u <- [step, employmentType]]
        <> [ AddedValueType (ValueType "Index" (Leaf (Variable "Index" "")) (HasUserType groups step) True)
           , AddedValueType (ValueType "Rate" (Leaf (Variable "Rate" "")) (HasUserType groups employmentType) True)
           ]
        <> concat
            [ [DefinedGroup (Group TType.Group u kind Nothing people), figure u name typed]
            | (u, kind, name, typed) <-
                [ (step7, step, "Index", "600")
                , (step4, step, "Index", "450")
                , (fullTime, employmentType, "Rate", "0.4")
                , (partTime, employmentType, "Rate", "0.2")
                ]
            ]
        <> [ Grouped (GroupLink.Link agents who group)
           | (who, theirs) <- [(ada, [step7, fullTime]), (blaise, [step4, fullTime]), (chloe, [step7, partTime])]
           , group <- theirs
           ]
        <> [AddedResourceType (ResourceType HType.ResourceType u Nothing) | u <- [euro, membership]]
        <> [ eventType membershipGranted (associations, people) membership
           , eventType payment (people, associations) euro
           , AddedCommitmentType (CommitmentType HType.CommitmentType membershipPromised Nothing associations people (IsItem resourceTypes membership) (quantity "1"))
           , -- the fee is written once, on the type: each fee owed carries this expression, never a typed number
             AddedCommitmentType (CommitmentType HType.CommitmentType feeOwed Nothing people associations (IsItem resourceTypes euro) fee)
           , AddedContractType (ContractType HType.ContractType membershipTerms Nothing [] OwnContracts)
           ]

{- | On 5 January the association grants each member a membership for 2026,
in return for the fee: one agreement per member, with the membership
promised, the fee owed in return, and the grant that fulfils the first.
-}
memberships :: [Payload]
memberships =
    concat
        [ AddedContract (Contract TType.Contract agreement membershipTerms)
            : exchange
                agreement
                (promise joined membershipPromised (jardiniers, who) (quantity "1") (of_ membership))
                (promise owed feeOwed (who, jardiniers) fee (of_ euro))
                <> [ happened granted membershipGranted (jardiniers, who) "1" (of_ membership) (instant 1 5)
                   , fulfils granted joined 1
                   ]
        | (who, agreement, joined, owed, granted) <-
            [ (ada, adaAgreement, adaMembership, adaFee, adaGranted)
            , (blaise, blaiseAgreement, blaiseMembership, blaiseFee, blaiseGranted)
            , (chloe, chloeAgreement, chloeMembership, chloeFee, chloeGranted)
            ]
        ]

-- | What the members paid, each payment assigned to the fee of the member who made it. Chloé paid nothing.
payments :: [Payload]
payments =
    [ happened adaPaid1 payment (ada, jardiniers) "100" (of_ euro) (instant 1 15)
    , fulfils adaPaid1 adaFee 100
    , happened adaPaid2 payment (ada, jardiniers) "140" (of_ euro) (instant 3 10)
    , fulfils adaPaid2 adaFee 140
    , -- the whole 200 € are assigned to a fee of 180 €, which the case wants refused: nothing
      -- refuses it yet, so the journal holds it and the views report the 20 € in excess
      happened blaisePaid payment (blaise, jardiniers) "200" (of_ euro) (instant 1 20)
    , fulfils blaisePaid blaiseFee 200
    ]

journal :: [Payload]
journal = configuration <> memberships <> payments

-- | The state after the journal, and after more facts.
members :: State
members = membersWith []

membersWith :: [Payload] -> State
membersWith more = replay (map processed (journal <> more))
