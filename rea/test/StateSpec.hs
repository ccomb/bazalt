{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

module StateSpec (spec) where

import Agent.Agent (Agent (Agent))
import Arbitrary ()
import Association
import Commitment.Fulfilment (Fulfilment (Fulfilment))
import Configuration.Zone (Zone (..))
import Data.List (sort)
import Data.Map.Strict qualified as Map
import Group.Link qualified as GroupLink
import Hierarchy.Type qualified as HType
import Ident.Fragment qualified as Ident
import Ident.Identifier (Identifier (Identifier))
import Ident.IdentifierType (IdentifierType (IdentifierType))
import MessageFlow (MessageFlow (..))
import Payload (Payload (..))
import Process.Process (Process (Process))
import Process.Reconcile (Reconciliation (Reconciliation))
import Rea.Hierarchy (groupsOf)
import Rea.State (ConfigKey (..), Entry (..), FieldKey (..), LinkKey (..), apply, empty, record, replay, scopeKey)
import Rea.State qualified as State
import ResourceType.Equivalence (Equivalence (Equivalence))
import Scope (Scope (..))
import Test.Hspec (Spec, it, shouldBe)
import Test.Hspec.QuickCheck (prop)
import Typed.Type qualified as TType

spec :: Spec
spec = do
    it "holds each item of the journal under its kind" $ do
        Map.keys association.agentTypes `shouldBe` [person, volunteer, associationType]
        Map.keys association.agents `shouldBe` [alix, hillWalkers]
        Map.keys association.groupTypes `shouldBe` [employmentType, step]
        Map.keys association.groups `shouldBe` [partTime, fullTime, step3]
        Map.keys association.resourceTypes `shouldBe` [euro, membership]
        Map.keys association.eventTypes `shouldBe` [membershipEvents]
        Map.keys association.events `shouldBe` [alixMembership]
        Map.keys association.grouped `shouldBe` [LinkKey alix partTime 0, LinkKey alix step3 0]
        Map.size association.identifierTypes `shouldBe` 9
        Map.size association.valueTypes `shouldBe` 3
        Map.size association.values `shouldBe` 4
        Map.size association.configs `shouldBe` 10
    it "knows the kind of each item and what is above it" $ do
        Map.lookup alix association.index `shouldBe` Just (Entry agents (Just person))
        Map.lookup volunteer association.index `shouldBe` Just (Entry agentTypes (Just person))
        Map.lookup person association.index `shouldBe` Just (Entry agentTypes Nothing)
        Map.size association.index `shouldBe` 14
    it "removes an item on a removal fact" $ do
        let s = after [RemovedAgent alix]
        Map.keys s.agents `shouldBe` [hillWalkers]
        Map.member alix s.index `shouldBe` False
    it "takes an item out of a group on an ungrouping fact" $
        groupsOf (after [Ungrouped (GroupLink.Link agents alix step3 0)]) alix `shouldBe` [partTime]
    it "replaces an identifier written a second time for the same item and name" $ do
        let s = after [named agents alix "Alix B."]
        Map.lookup (FieldKey agents alix "Name") s.identifiers `shouldBe` Just (Identifier agents alix "Name" [Ident.Free "Alix B."])
        Map.size s.identifiers `shouldBe` Map.size association.identifiers
    it "renames the identifiers of an identifier type that changes its name" $ do
        let old = IdentifierType "Name" [Ident.Free ""] (HasType agents) True True
            new = IdentifierType "Full name" [Ident.Free ""] (HasType agents) True True
            s = after [ChangedIdentifierType old new]
        Map.member (FieldKey agents alix "Full name") s.identifiers `shouldBe` True
        Map.member (FieldKey agents alix "Name") s.identifiers `shouldBe` False
        Map.member (FieldKey groups partTime "Name") s.identifiers `shouldBe` True
    it "drops the identifiers of an identifier type that is removed" $ do
        let s = after [RemovedIdentifierType (IdentifierType "Name" [Ident.Free ""] (HasType agents) True True)]
        Map.member (FieldKey agents alix "Name") s.identifiers `shouldBe` False
        Map.member (FieldKey groups partTime "Name") s.identifiers `shouldBe` True
    it "drops the reconciliations of a process that is removed" $ do
        let renewal = nth 50
            facts = [AddedProcess (Process TType.Process renewal (nth 51)), Reconciled (Reconciliation 1 alixMembership renewal)]
        Map.size (after facts).reconciliations `shouldBe` 1
        Map.size (after (facts <> [RemovedProcess renewal])).reconciliations `shouldBe` 0
    it "drops the reconciliations of an event that is removed" $ do
        let assigned = Reconciled (Reconciliation 1 alixMembership (nth 50))
        Map.size (after [assigned]).reconciliations `shouldBe` 1
        Map.size (after [assigned, RemovedEvent alixMembership]).reconciliations `shouldBe` 0
    it "drops the fulfilments of an event or of a commitment that is removed" $ do
        let paid = Fulfilled (Fulfilment (nth 60) (nth 61) 1)
        Map.size (after [paid]).fulfilments `shouldBe` 1
        Map.size (after [paid, RemovedEvent (nth 60)]).fulfilments `shouldBe` 0
        Map.size (after [paid, RemovedCommitment (nth 61)]).fulfilments `shouldBe` 0
    it "drops the equivalences of a resource type that is removed" $ do
        let rate = DefinedEquivalence (Equivalence (nth 62) (nth 63) 2 0)
        Map.size (after [rate]).equivalences `shouldBe` 1
        Map.size (after [rate, RemovedResourceType (nth 62)]).equivalences `shouldBe` 0
        Map.size (after [rate, RemovedResourceType (nth 63)]).equivalences `shouldBe` 0
    it "replays only the processed messages" $ do
        let newcomer = AddedAgent (Agent TType.Agent (nth 12) person)
            waiting = flowing Requested newcomer
            refused = flowing (Error "refused") newcomer
        replay (map processed journal <> [waiting, refused]) `shouldBe` association
        replay [waiting, refused] `shouldBe` empty
        record waiting association `shouldBe` association
        record (processed newcomer) association `shouldBe` apply newcomer association
    it "keeps the configurations in the studio's order: menus first, then the zones by their name" $ do
        let anything = scopeKey Anything
        sort [ZoneKey SmallcardZone anything, ZoneKey MenuZone anything, MenuKey HType.ResourceType alix, MenuKey HType.AgentType alix]
            `shouldBe` [MenuKey HType.AgentType alix, MenuKey HType.ResourceType alix, ZoneKey MenuZone anything, ZoneKey SmallcardZone anything]
    prop "applies any fact to any state" $ \payloads ->
        let s = foldl' (flip apply) association (payloads :: [Payload])
         in s == s
