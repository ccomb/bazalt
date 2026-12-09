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
import Data.Time.Calendar (fromGregorian)
import Data.Time.Clock.POSIX (POSIXTime)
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
import Rea.Calendar (startOf)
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

-- The year after: the fee of 2027 that Ada owes.
adaFee2027 :: UUID
adaFee2027 = nth 106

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

-- | The figure a group carries under that name, from the beginning.
figure :: UUID -> Text -> Text -> Payload
figure = figureFrom 0

-- | The figure a group carries under that name from an instant on.
figureFrom :: POSIXTime -> UUID -> Text -> Text -> Payload
figureFrom since group name typed = AddedValue (Value groups group name (Leaf (Variable name typed)) since)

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

{- | A commitment agreed on 5 January, the day the memberships are granted,
and due on the day given: the membership on that same day, the fee by
31 March.
-}
promise :: UUID -> UUID -> (UUID, UUID) -> Expression -> Flow -> POSIXTime -> Commitment
promise u kind (provider, receiver) qty flow due =
    Commitment
        { what = TType.Commitment
        , uuid = u
        , when = due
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
        <> [ Grouped (GroupLink.Link agents who group 0)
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
                (promise joined membershipPromised (jardiniers, who) (quantity "1") (of_ membership) (instant 1 5))
                (promise owed feeOwed (who, jardiniers) fee (of_ euro) (instant 3 31))
                <> [ happened granted membershipGranted (jardiniers, who) "1" (of_ membership) (instant 1 5)
                   , fulfils granted joined 1
                   ]
        | (who, agreement, joined, owed, granted) <-
            [ (ada, adaAgreement, adaMembership, adaFee, adaGranted)
            , (blaise, blaiseAgreement, blaiseMembership, blaiseFee, blaiseGranted)
            , (chloe, chloeAgreement, chloeMembership, chloeFee, chloeGranted)
            ]
        ]

{- | What the members paid, each payment assigned to the fee of the member who
made it, for no more than what is left to pay on it. Chloé paid nothing.
-}
payments :: [Payload]
payments =
    [ happened adaPaid1 payment (ada, jardiniers) "100" (of_ euro) (instant 1 15)
    , fulfils adaPaid1 adaFee 100
    , happened adaPaid2 payment (ada, jardiniers) "140" (of_ euro) (instant 3 10)
    , fulfils adaPaid2 adaFee 140
    , -- of the 200 € Blaise paid, 180 € are all his fee can take: the 20 € in excess stay unassigned
      happened blaisePaid payment (blaise, jardiniers) "200" (of_ euro) (instant 1 20)
    , fulfils blaisePaid blaiseFee 180
    ]

journal :: [Payload]
journal = configuration <> memberships <> payments

{- | A member the case does not have: Dora, retired, on step 7. The rate 0.1
of the retired holds from 1 June 2026 only, and she owes one fee agreed on
5 January, before that day, and one agreed on 5 June.
-}
dora, retired, doraEarlyFee, doraLateFee :: UUID
dora = nth 14
retired = nth 26
doraEarlyFee = nth 107
doraLateFee = nth 108

doraJoins :: [Payload]
doraJoins =
    [ AddedAgent (Agent TType.Agent dora person)
    , DefinedGroup (Group TType.Group retired employmentType Nothing people)
    , figureFrom (instant 6 1) retired "Rate" "0.1"
    , Grouped (GroupLink.Link agents dora step7 0)
    , Grouped (GroupLink.Link agents dora retired 0)
    , AddedCommitment (promise doraEarlyFee feeOwed (dora, jardiniers) fee (of_ euro) (instant 9 30))
    , AddedCommitment (promise doraLateFee feeOwed (dora, jardiniers) fee (of_ euro) (instant 9 30)){agreed = instant 6 5}
    ]

-- | An instant of 2027.
in2027 :: Int -> Int -> POSIXTime
in2027 month = startOf . fromGregorian 2027 month

-- | On 1 March 2027 Blaise moves from step 4 to step 7.
blaiseMoves :: [Payload]
blaiseMoves =
    [ Ungrouped (GroupLink.Link agents blaise step4 (in2027 3 1))
    , Grouped (GroupLink.Link agents blaise step7 (in2027 3 1))
    ]

{- | The fees Blaise owes for 2027 and for 2028, each agreed on 5 January of
its year: the first before he moves, the second after.
-}
blaiseFee2027, blaiseFee2028 :: UUID
blaiseFee2027 = nth 109
blaiseFee2028 = nth 110

blaiseLaterFees :: [Payload]
blaiseLaterFees =
    [ AddedCommitment (promise u feeOwed (blaise, jardiniers) fee (of_ euro) agreed){agreed}
    | (u, agreed) <- [(blaiseFee2027, in2027 1 5), (blaiseFee2028, startOf (fromGregorian 2028 1 5))]
    ]

-- | From 1 January 2027 the rate of full time is 0.5.
rateOf2027 :: Payload
rateOf2027 = figureFrom (in2027 1 1) fullTime "Rate" "0.5"

-- | The fee Ada owes for 2027, agreed on 5 January 2027 and to be paid by 31 March 2027.
feeOf2027 :: Payload
feeOf2027 = AddedCommitment (promise adaFee2027 feeOwed (ada, jardiniers) fee (of_ euro) (in2027 3 31)){agreed = in2027 1 5}

-- | The state after the journal, and after more facts.
members :: State
members = membersWith []

membersWith :: [Payload] -> State
membersWith more = replay (map processed (journal <> more))

-- | The state after a fact written before the whole journal, then more facts.
writtenFirst :: Payload -> [Payload] -> State
writtenFirst first more = replay (map processed ([first] <> journal <> more))
