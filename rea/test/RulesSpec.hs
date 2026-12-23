{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

module RulesSpec (spec) where

import Agent.Agent (Agent (Agent))
import AgentType.AgentType (AgentType (AgentType))
import Arbitrary ()
import Association qualified
import Commitment.Commitment (Commitment (..))
import Commitment.Fulfilment (Fulfilment (Fulfilment))
import CommitmentType.CommitmentType (CommitmentType (CommitmentType))
import Contract.Contract (Contract (Contract))
import ContractType.ContractType (ContractType (ContractType))
import ContractType.Term (Base (..), Effect (..), Party (..), Reach (..), Term (..), Trigger (..))
import Control.Monad (foldM)
import Data.Either (isRight)
import Data.Foldable (find, for_)
import Data.List (mapAccumL)
import Data.Map.Strict qualified as Map
import Data.Maybe (catMaybes, isJust)
import Data.Ratio ((%))
import Data.Set qualified as Set
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import EventType.EventType (EventType (..), Transfer (..))
import Flow (Flow (..))
import Group.Group (Group (Group))
import Group.Link qualified as GroupLink
import GroupType.GroupType (GroupType (GroupType))
import Hierarchy.Type qualified as HType
import Importer
import Members qualified
import Message (Message (Message))
import MessageFlow (MessageFlow (Processed, Requested))
import Metadata (Metadata (Metadata))
import Payload (Payload (..))
import Process.Reconcile (Reconciliation (Reconciliation))
import ProcessType.ProcessType (ProcessType (ProcessType))
import Rea.Eval (EvalError (NotANumber))
import Rea.Exchange (links)
import Rea.Problem (Problem (NoQuantity, NoReturn))
import Rea.Rules (Refusal (..), check, checkMessage)
import Rea.Rules qualified as Rules
import Rea.State (apply, empty, record)
import Rea.State qualified as Journal (Entered (..), FulfilmentKey (..), State (..))
import Rea.Status (carriedByNo, counted)
import Rea.Terms (Created (amount, provider, receiver, source, uuid), Outcome (..), Source (..), outcomes)
import Resource.Resource (Resource (Resource))
import ResourceType.Equivalence (Equivalence (Equivalence))
import ResourceType.ResourceType (ResourceType (ResourceType))
import Scope (Scope (..))
import Status (Answer (..), Born (..), Mark (..), Status (..))
import Test.Hspec
import Test.Hspec.QuickCheck (prop)
import Tree qualified
import Type (Type (..))
import Typed.Type qualified as TType

-- | The facts of a journal that are refused, each one checked against the facts before it.
refused :: [Payload] -> [(Payload, Refusal)]
refused = catMaybes . snd . mapAccumL (\s fact -> (apply fact s, either (Just . (fact,)) (const Nothing) (check s fact))) empty

-- What the tests add to the importer's journal.
nowhere, keeper, depot, warehouseOut, packing, newcomer, extra, another, newTerms, newLot :: UUID
nowhere = nth 999
keeper = nth 400
depot = nth 401
warehouseOut = nth 402
packing = nth 403
newcomer = nth 404
extra = nth 405
another = nth 406
newTerms = nth 407
newLot = nth 408

resourceTypes, lots, contracts, processes :: Type
resourceTypes = HType HType.ResourceType
lots = TType TType.Resource
contracts = TType TType.Contract
processes = TType TType.Process

-- | An event type that hands goods over, as the importer's one does, for a test to restrict.
handOver :: UUID -> EventType
handOver u =
    EventType
        { what = HType.EventType
        , uuid = u
        , parent = Just goodsHandOver
        , providers = HasType agents
        , receivers = HasType agents
        , resources = Anything
        , createResource = False
        , qty = quantity "1"
        , transfers = Control
        }

{- | Warehouse keepers, one of them, and the hand-over out of a warehouse
that only a keeper provides.
-}
warehouse :: [Payload]
warehouse =
    [ AddedAgentType (AgentType HType.AgentType keeper Nothing)
    , AddedAgent (Agent TType.Agent depot keeper)
    , AddedEventType (handOver warehouseOut){providers = HasUserType agents keeper}
    ]

-- | The tax Soleil Import owes the State on the delivery of 6 May: a commitment a term created.
taxOnFirstDelivery :: Maybe Created
taxOnFirstDelivery = find (\c -> c.source == Fulfilling sale1 call1 && c.provider == soleil) (snd (outcomes importer (links importer))).created

-- | Soleil Import pays the State on 20 June.
taxPayment :: Payload
taxPayment = happened extra payment (soleil, france) "570" (of_ euro) (instant 6 20)

-- | A promise of money from Givre et Fils, for a test to link.
moneyFrom :: UUID -> Commitment
moneyFrom u = promise u moneyOwed (givre, soleil) "100" (of_ euro) (instant 6 1, instant 6 30)

spec :: Spec
spec = do
    describe "the journals of the two cases" $ do
        it "accepts every fact of the importer, each one after those before it" $
            refused journal `shouldBe` []
        it "accepts a credit note and goods a customer returns: each an exchange the other way round" $
            refused (journal <> creditNote <> customerReturn) `shouldBe` []
        it "accepts every fact of the members' association" $
            refused Members.journal `shouldBe` []
        it "accepts every fact of the association whose fee is a value" $
            refused Association.journal `shouldBe` []
        it "accepts every commitment of the importer entered again as it is" $
            [(c.uuid, refusal) | AddedCommitment c <- journal, Left refusal <- [check importer (AddedCommitment c)]] `shouldBe` []

    describe "what the importer's case says must be refused" $ do
        it "refuses a delivery to Givre et Fils of more than it called" $ do
            let s = importerWith [happened extra foodSoldInFrance (soleil, givre) "300" (lot lotA) (instant 5 21)]
            check s (fulfils extra call2 300) `shouldBe` Left (FulfilledBeyondPromise call2 300)
        it "refuses a call that takes more than what is left of the volume" $ do
            let third howMuch = AddedCommitment (promise another call (soleil, givre) howMuch (of_ alphonso) (instant 6 1, instant 6 10)){within = Just givreVolume}
            check importer (third "1800") `shouldBe` Right ()
            check importer (third "2000") `shouldBe` Left (CalledBeyondPromise givreVolume 200)
        it "refuses a payment that fulfils a commitment that does not exist" $
            check importer (fulfils payGivre nowhere 100) `shouldBe` Left (Unknown commitments nowhere)
        it "refuses goods handed over out of the warehouse by the customer, when only a keeper provides" $ do
            let s = importerWith warehouse
                out provider receiver = happened extra warehouseOut (provider, receiver) "900" (lot lotA) (instant 6 2)
            check s (out givre quai) `shouldBe` Left (ProviderOutOfScope givre warehouseOut)
            check s (out depot givre) `shouldBe` Right ()

    describe "what fulfils a commitment" $ do
        it "is the thing it promises: dollars do not pay a debt in euros, whatever the quantity" $ do
            let paid unit = importerWith [AddedCommitment (moneyFrom another), happened extra payment (givre, soleil) "100" (of_ unit) (instant 6 30)]
            check (paid dollar) (fulfils extra another 100) `shouldBe` Left (FulfilledInAnotherKind another dollar euro)
            check (paid euro) (fulfils extra another 100) `shouldBe` Right ()
        it "is a lot of the type promised: kesar purée does not deliver alphonso purée" $ do
            -- what is left of the volume Givre et Fils agreed on, which promises alphonso purée
            let delivered thing = importerWith [happened extra foodSoldInFrance (soleil, givre) "1" thing (instant 5 21)]
            check (delivered (lot lotK)) (fulfils extra givreVolume 1) `shouldBe` Left (FulfilledInAnotherKind givreVolume lotK alphonso)
            check (delivered (lot lotA)) (fulfils extra givreVolume 1) `shouldBe` Right ()
        it "may be of a type under the one promised" $ do
            let cash = nth 407
                paid = importerWith [AddedResourceType (ResourceType HType.ResourceType cash (Just euro)), AddedCommitment (moneyFrom another), happened extra payment (givre, soleil) "100" (of_ cash) (instant 6 30)]
            check paid (fulfils extra another 100) `shouldBe` Right ()
        it "is the currency of a commitment a term created" $
            for_ taxOnFirstDelivery $ \owed ->
                check (importerWith [happened extra payment (soleil, france) "570" (of_ dollar) (instant 6 20)]) (fulfils extra owed.uuid 569.25)
                    `shouldBe` Left (FulfilledInAnotherKind owed.uuid dollar euro)
        it "is the very lot, when the commitment names one: another lot of the same purée does not deliver it" $ do
            let twin = nth 408
                reserved thing =
                    importerWith
                        [ AddedResource (Resource TType.Resource twin alphonso 500)
                        , AddedCommitment (promise another goodsOrder (soleil, givre) "100" (lot lotA) (instant 6 1, instant 6 5))
                        , happened extra foodSoldInFrance (soleil, givre) "100" thing (instant 6 5)
                        ]
            check (reserved (ResourceFlow (Resource TType.Resource twin alphonso 500))) (fulfils extra another 100) `shouldBe` Left (FulfilledInAnotherKind another twin lotA)
            check (reserved (lot lotA)) (fulfils extra another 100) `shouldBe` Right ()
        it "is read from the journal: a flow that says the kesar lot is alphonso purée does not make it so" $ do
            let lying = importerWith [happened extra foodSoldInFrance (soleil, givre) "1" (ResourceFlow (Resource TType.Resource lotK alphonso 2000)) (instant 5 21)]
            check lying (fulfils extra givreVolume 1) `shouldBe` Left (FulfilledInAnotherKind givreVolume lotK alphonso)
        it "holds when the event is entered again: the payment of Givre et Fils cannot become dollars" $ do
            let paidIn unit = happened payGivre payment (givre, soleil) "10919.25" (of_ unit) (instant 6 12)
            check importer (paidIn dollar) `shouldBe` Left (FulfilledInAnotherKind givreOwes dollar euro)
            check importer (paidIn euro) `shouldBe` Right ()
        it "holds when the commitment is entered again: what Givre et Fils owes, already paid in euros, cannot become dollars" $
            [check importer (AddedCommitment c{flow = of_ dollar}) | AddedCommitment c <- journal, c.uuid == givreOwes]
                `shouldBe` [Left (FulfilledInAnotherKind givreOwes euro dollar)]

    describe "a quantity fulfilled" $ do
        it "counts the tax a term adds to the price of an invoice line, and no more" $ do
            let (_, owed, _) = storageLine 0
                s = importerWith [happened extra payment (soleil, quai) "111" (of_ euro) (instant 7 1)]
            check s (fulfils extra owed 110.40) `shouldBe` Right ()
            check s (fulfils extra owed 110.41) `shouldBe` Left (FulfilledBeyondPromise owed (1 % 100))
        it "may be that of a commitment a term created, up to its amount" $ do
            (.amount) <$> taxOnFirstDelivery `shouldBe` Just 569.25
            for_ taxOnFirstDelivery $ \owed -> do
                check (importerWith [taxPayment]) (fulfils extra owed.uuid 569.25) `shouldBe` Right ()
                check (importerWith [taxPayment]) (fulfils extra owed.uuid 570) `shouldBe` Left (FulfilledBeyondPromise owed.uuid (3 % 4))
        it "is refused with both reasons when a term that may add to the price could not be computed" $ do
            -- a taxed delivery against a commitment nothing is given in return for: the tax has no value to apply to
            let unpriced =
                    [ AddedCommitment (promise another goodsOrder (soleil, givre) "100" (of_ alphonso) (instant 6 1, instant 6 5))
                    , happened extra foodSoldInFrance (soleil, givre) "100" (lot lotA) (instant 6 5)
                    , fulfils extra another 100
                    ]
            refused (journal <> unpriced) `shouldBe` []
            check (importerWith unpriced) (fulfils payGivre givreOwes 30000) `shouldBe` Left (FulfilledBeyondKnownPromise givreOwes 8389.20 (NoReturn another))
            -- another payment asked to take all that fits is refused too: what does not fit may be owed after all
            Rules.room (importerWith unpriced) givreOwes 30000 `shouldBe` Left (FulfilledBeyondKnownPromise givreOwes 19308.45 (NoReturn another))
            Rules.room (importerWith unpriced) givreOwes 100 `shouldBe` Right 100
        it "takes of what is offered all that fits, when nothing leaves its price in doubt: the 10,691.55 € still owed" $ do
            Rules.room (importerWith []) givreOwes 30000 `shouldBe` Right 10691.55
            Rules.room (importerWith []) givreOwes 100 `shouldBe` Right 100
        it "is refused without that doubt when the term that failed adds nothing to a price: a tax that lacks the rate of its day" $ do
            -- without a rate, the Swiss tax in francs cannot be computed, but the 52 € added to the invoice of Glaces du Léman are known
            let unrated = importerWith [RemovedEquivalence (Equivalence euro franc (95 % 100) (instant 6 1)), happened extra payment (glaces, soleil) "2100" (of_ euro) (instant 7 10)]
            check unrated (fulfils extra glacesOwes 2052) `shouldBe` Right ()
            check unrated (fulfils extra glacesOwes 2100) `shouldBe` Left (FulfilledBeyondPromise glacesOwes 48)
        it "is refused with the reason when what is promised cannot be computed" $ do
            let s = importerWith [AddedCommitment (promise another goodsOrder (ratna, soleil) "a lot" (of_ kesar) (instant 6 1, instant 6 30))]
            check s (fulfils shipK another 1) `shouldBe` Left (Uncomputable (NoQuantity another (NotANumber "a lot")))

    describe "what a fact points at" $ do
        it "must be in the journal" $ do
            check importer (AddedAgent (Agent TType.Agent newcomer nowhere)) `shouldBe` Left (Unknown (HType HType.AgentType) nowhere)
            check importer (happened extra goodsHandOver (quai, nowhere) "1" (lot lotA) (instant 6 2)) `shouldBe` Left (Unknown agents nowhere)
            check importer (happened extra goodsHandOver (quai, givre) "1" (of_ nowhere) (instant 6 2)) `shouldBe` Left (Unknown resourceTypes nowhere)
            check importer (AddedCommitment (moneyFrom another){contract = Just nowhere}) `shouldBe` Left (Unknown contracts nowhere)
            check importer (Reconciled (Reconciliation 1 sale1 nowhere)) `shouldBe` Left (Unknown processes nowhere)
            check importer (AddedEventType (handOver warehouseOut){providers = HasUserType agents nowhere}) `shouldBe` Left (Unknown (HType HType.AgentType) nowhere)
        it "must be of the kind the fact needs" $
            check importer (AddedAgent (Agent TType.Agent newcomer euro)) `shouldBe` Left (WrongKind (HType HType.AgentType) euro resourceTypes)
        it "may be the resource an event creates, when its type says it creates one" $ do
            let s = importerWith [AddedEventType (handOver packing){createResource = True}]
                packed kind = happened extra kind (ratna, ocean) "500" (ResourceFlow (Resource TType.Resource newLot kesar 500)) (instant 6 1)
            check s (packed packing) `shouldBe` Right ()
            check s (packed goodsHandOver) `shouldBe` Left (Unknown lots newLot)

    describe "what the association's case says must be refused" $ do
        it "refuses a payment assigned to a fee for more than what is left to pay on it" $ do
            check Members.members (fulfils Members.blaisePaid Members.blaiseFee 200) `shouldBe` Left (FulfilledBeyondPromise Members.blaiseFee 20)
            let late = happened extra Members.payment (Members.ada, Members.jardiniers) "10" (of_ Members.euro) (instant 3 20)
            check (Members.membersWith [late]) (fulfils extra Members.adaFee 10) `shouldBe` Left (FulfilledBeyondPromise Members.adaFee 10)
        it "refuses a membership granted to an agent who is not a person" $ do
            let granted receiver = happened extra Members.membershipGranted (Members.jardiniers, receiver) "1" (of_ Members.membership) (instant 1 5)
            check Members.members (granted Members.jardiniers) `shouldBe` Left (ReceiverOutOfScope Members.jardiniers Members.membershipGranted)
            check Members.members (granted Members.chloe) `shouldBe` Right ()
        it "refuses to take a member out of a step from a day he is not on it" $ do
            let out step since = Ungrouped (GroupLink.Link Members.agents Members.blaise step since)
                moved = Members.membersWith Members.blaiseMoves
            check moved (out Members.step7 0) `shouldBe` Left (NotInGroup Members.blaise Members.step7)
            check moved (out Members.step7 (Members.in2027 2 28)) `shouldBe` Left (NotInGroup Members.blaise Members.step7)
            check moved (out Members.step7 (Members.in2027 3 1)) `shouldBe` Right ()
            check moved (out Members.step4 (Members.in2027 3 1)) `shouldBe` Left (NotInGroup Members.blaise Members.step4)
            check moved (out Members.step4 0) `shouldBe` Right ()

    describe "the scopes of a type" $ do
        it "refuse a membership granted to an agent who is not a person" $ do
            let granted receiver = happened extra Association.membershipEvents (Association.hillWalkers, receiver) "1" Association.membershipFlow 0
            check Association.association (granted Association.hillWalkers) `shouldBe` Left (ReceiverOutOfScope Association.hillWalkers Association.membershipEvents)
            check Association.association (granted Association.alix) `shouldBe` Right ()
        it "refuse a membership granted in something else than a membership" $
            check Association.association (happened extra Association.membershipEvents (Association.hillWalkers, Association.alix) "1" (of_ Association.euro) 0)
                `shouldBe` Left (ResourceOutOfScope Association.euro Association.membershipEvents)

    describe "the partner of a commitment" $ do
        it "is the only one: a second commitment given in return is refused" $ do
            check importer (AddedCommitment (moneyFrom another){inReturnFor = Just givreVolume}) `shouldBe` Left (AlreadyPaired givreVolume)
            check importer (AddedCommitment (moneyFrom another){inReturnFor = Just givreOwes}) `shouldBe` Left (AlreadyPaired givreOwes)
        it "may be said on both sides of the pair" $ do
            let given = (promise givreVolume volume (soleil, givre) "9000" (of_ alphonso) (instant 4 15, instant 9 30)){contract = Just saleContract}
            check importer (AddedCommitment given{inReturnFor = Just givreOwes}) `shouldBe` Right ()
        it "is never the commitment itself" $
            check importer (AddedCommitment (moneyFrom another){inReturnFor = Just another}) `shouldBe` Left (InReturnForItself another)

    describe "a commitment made within another" $
        it "is never within itself, directly or not" $ do
            let broad = promise givreVolume volume (soleil, givre) "9000" (of_ alphonso) (instant 4 15, instant 9 30)
            check importer (AddedCommitment broad{within = Just givreVolume}) `shouldBe` Left (WithinItself givreVolume)
            check importer (AddedCommitment broad{within = Just call1}) `shouldBe` Left (WithinItself givreVolume)

    describe "an item still in use" $ do
        it "is not removed, and the refusal names what still uses it" $ do
            check importer (RemovedAgent givre) `shouldBe` Left (StillInUse agents givre sale1)
            check importer (RemovedResource lotA) `shouldBe` Left (StillInUse lots lotA shipA)
            check importer (RemovedResourceType euro) `shouldBe` Left (StillInUse resourceTypes euro payFreight)
            check importer (RemovedAgentType company) `shouldBe` Left (StillInUse (HType HType.AgentType) company soleil)
            check importer (RemovedEventType rightsHandOver) `shouldBe` Left (StillInUse (HType HType.EventType) rightsHandOver goodsBoughtAbroad)
            check importer (RemovedContractType plainTerms) `shouldBe` Left (StillInUse (HType HType.ContractType) plainTerms freightContract)
            check importer (RemovedContract saleContract) `shouldBe` Left (StillInUse contracts saleContract givreVolume)
            check importer (RemovedCommitment givreVolume) `shouldBe` Left (StillInUse commitments givreVolume call1)
            check importer (RemovedCommitment orderA) `shouldBe` Left (StillInUse commitments orderA shipA)
            check importer (RemovedProcess d2) `shouldBe` Left (StillInUse processes d2 shipK)
        it "is an event type a process type lists, and a group another group is under" $ do
            let listed = importerWith [eventType packing Nothing Rights, AddedProcessType (ProcessType HType.ProcessType another Nothing (Set.singleton packing))]
                nested =
                    importerWith
                        [ AddedGroupType (GroupType HType.GroupType extra Nothing True Tree.Flat)
                        , DefinedGroup (Group TType.Group newcomer extra Nothing Anything)
                        , DefinedGroup (Group TType.Group another extra (Just newcomer) Anything)
                        ]
            check listed (RemovedEventType packing) `shouldBe` Left (StillInUse (HType HType.EventType) packing another)
            check nested (RemovedGroup newcomer) `shouldBe` Left (StillInUse (TType TType.Group) newcomer another)
            check nested (RemovedGroup another) `shouldBe` Right ()
        it "is what a term names for the commitments it creates: the State of a tax law, the type of a tax owed" $ do
            check importer (RemovedAgent france) `shouldBe` Left (StillInUse agents france (nth 304))
            check importer (RemovedCommitmentType taxOwed) `shouldBe` Left (StillInUse (HType HType.CommitmentType) taxOwed (nth 304))
        it "is removed once nothing names it" $ do
            check (importerWith [AddedAgent (Agent TType.Agent newcomer company)]) (RemovedAgent newcomer) `shouldBe` Right ()
            check importer (RemovedEvent out2) `shouldBe` Right ()
        it "is not an event for what it fulfils or the process it belongs to: they leave with it, and its commitment can follow" $ do
            let recorded =
                    importerWith
                        [ AddedCommitment (moneyFrom another)
                        , happened extra payment (givre, soleil) "100" (of_ euro) (instant 6 30)
                        , fulfils extra another 100
                        , Reconciled (Reconciliation 100 extra d2)
                        ]
            check recorded (RemovedCommitment another) `shouldBe` Left (StillInUse commitments another extra)
            check recorded (RemovedEvent extra) `shouldBe` Right ()
            check (apply (RemovedEvent extra) recorded) (RemovedCommitment another) `shouldBe` Right ()
        it "is not a resource type for its equivalences: those of the pallet leave with it" $
            check importer (RemovedResourceType pallet) `shouldBe` Right ()
        it "is a delivery while the tax a term created from it is paid: the payment is taken back first" $ do
            taxOnFirstDelivery `shouldSatisfy` isJust
            for_ taxOnFirstDelivery $ \owed -> do
                let paid = importerWith [taxPayment, fulfils extra owed.uuid 569.25]
                check paid (Unfulfilled (Fulfilment sale1 call1 4500)) `shouldBe` Left (UndoesFulfilled owed.uuid)
                check paid (RemovedEvent sale1) `shouldBe` Left (UndoesFulfilled owed.uuid)
                check paid (RemovedEvent extra) `shouldBe` Right ()
                check (apply (RemovedEvent extra) paid) (RemovedEvent sale1) `shouldBe` Right ()
                check paid (Unfulfilled (Fulfilment extra owed.uuid 569.25)) `shouldBe` Right ()
                check importer (Unfulfilled (Fulfilment sale1 call1 4500)) `shouldBe` Right ()
        it "is an event type moved, a commitment type moved or a contract given another type, while what a term created through it is paid" $ do
            -- the first delivery is of a kind of sale of its own, under the one the tax fires on: moved elsewhere, its tax would be undone
            let daily = nth 950
                asDaily = [eventType daily (Just foodSoldInFrance) Rights, happened sale1 daily (soleil, givre) "4500" (lot lotA) (instant 5 6)]
            for_ taxOnFirstDelivery $ \owed -> do
                let paid = importerWith (asDaily <> [taxPayment, fulfils extra owed.uuid 569.25])
                check paid (eventType daily (Just rightsHandOver) Rights) `shouldBe` Left (UndoesFulfilled owed.uuid)
                check paid (eventType daily (Just foodSoldInFrance) Rights) `shouldBe` Right ()
                check (importerWith asDaily) (eventType daily (Just rightsHandOver) Rights) `shouldBe` Right ()
            -- the sale contract makes the seller owe a levy on each call: a kind of commitment under "ordered", which the call is put under
            let ordered = nth 951
                kindOf u parent = AddedCommitmentType (CommitmentType HType.CommitmentType u parent (HasType agents) (HasType agents) Anything (quantity "1"))
                levy = term 952 (WhenCommitted (HasUserType commitments ordered)) (tax (Collector france Nothing) (1 % 100) TriggerProvider (Named france))
                saleLaw = AddedContractType (ContractType HType.ContractType saleTerms Nothing [levy] OwnContracts)
                levied = [kindOf ordered Nothing, kindOf call (Just ordered), saleLaw]
                onFirstCall = find (\c -> c.source == Agreed call1 && c.provider == soleil) (snd (outcomes (importerWith levied) (links (importerWith levied)))).created
            onFirstCall `shouldSatisfy` isJust
            for_ onFirstCall $ \owed -> do
                let paid = importerWith (levied <> [taxPayment, fulfils extra owed.uuid owed.amount])
                check paid (kindOf call Nothing) `shouldBe` Left (UndoesFulfilled owed.uuid)
                check paid (kindOf call (Just ordered)) `shouldBe` Right ()
                check paid (AddedContract (Contract TType.Contract saleContract plainTerms)) `shouldBe` Left (UndoesFulfilled owed.uuid)
                check paid (AddedContract (Contract TType.Contract saleContract saleTerms)) `shouldBe` Right ()
                check (importerWith levied) (kindOf call Nothing) `shouldBe` Right ()
            -- the delivery or the call itself entered again: as another kind of event, or in a contract of another type
            for_ taxOnFirstDelivery $ \owed -> do
                let paid = importerWith [taxPayment, fulfils extra owed.uuid 569.25]
                    delivered kind = happened sale1 kind (soleil, givre) "4500" (lot lotA) (instant 5 6)
                check paid (delivered rightsHandOver) `shouldBe` Left (UndoesFulfilled owed.uuid)
                check paid (delivered foodSoldInFrance) `shouldBe` Right ()
                check importer (delivered rightsHandOver) `shouldBe` Right ()
            let called kind = AddedCommitment (promise call1 kind (soleil, givre) "4500" (of_ alphonso) (instant 4 28, instant 5 6)){within = Just givreVolume}
            for_ onFirstCall $ \owed -> do
                let paid = importerWith (levied <> [taxPayment, fulfils extra owed.uuid owed.amount])
                check paid (called goodsOrder) `shouldBe` Left (UndoesFulfilled owed.uuid)
                check paid (called call) `shouldBe` Right ()
            -- the Swiss tax is owed in francs on a price in euros: without the rate of its day it is no longer created
            let rate = Equivalence euro franc (95 % 100) (instant 6 1)
                swissOwed = find (\c -> c.source == Fulfilling apricotOut glacesOrder && c.provider == soleil) (snd (outcomes importer (links importer))).created
            swissOwed `shouldSatisfy` isJust
            for_ swissOwed $ \owed -> do
                let paid = importerWith [happened extra payment (soleil, owed.receiver) "1000" (of_ franc) (instant 7 20), fulfils extra owed.uuid owed.amount]
                check paid (RemovedEquivalence rate) `shouldBe` Left (UndoesFulfilled owed.uuid)
                check importer (RemovedEquivalence rate) `shouldBe` Right ()
            -- the rate said of the types above, a second rate as near with another answer leaves none to choose
            let eurozone = nth 960
                swissMoney = nth 961
                kind u parent = AddedResourceType (ResourceType HType.ResourceType u parent)
                above = [kind eurozone Nothing, kind swissMoney Nothing, kind euro (Just eurozone), kind franc (Just swissMoney), RemovedEquivalence rate, DefinedEquivalence (Equivalence eurozone franc (95 % 100) (instant 6 1))]
                second = DefinedEquivalence (Equivalence euro swissMoney 1 (instant 6 1))
            for_ swissOwed $ \owed -> do
                let paid = importerWith (above <> [happened extra payment (soleil, owed.receiver) "1000" (of_ franc) (instant 7 20), fulfils extra owed.uuid owed.amount])
                check paid second `shouldBe` Left (UndoesFulfilled owed.uuid)
                check paid (DefinedEquivalence (Equivalence euro swissMoney (95 % 100) (instant 6 1))) `shouldBe` Right ()
                check (importerWith above) second `shouldBe` Right ()

    describe "the kind of an item" $ do
        it "is the one a removal says: removed as a group, an agent would only lose its place in the index" $ do
            check importer (RemovedGroup givre) `shouldBe` Left (WrongKind (TType TType.Group) givre agents)
            check importer (RemovedAgent goodsHandOver) `shouldBe` Left (WrongKind agents goodsHandOver (HType HType.EventType))
            check importer (RemovedEvent orderA) `shouldBe` Left (WrongKind events orderA commitments)
        it "is that of an item of the journal: nothing is removed that is not there" $
            check importer (RemovedAgent nowhere) `shouldBe` Left (Unknown agents nowhere)
        it "does not change: an identifier taken by an item is not given to an item of another kind" $ do
            check importer (AddedAgent (Agent TType.Agent goodsHandOver company)) `shouldBe` Left (WrongKind agents goodsHandOver (HType HType.EventType))
            check importer (AddedAgent (Agent TType.Agent givre company)) `shouldBe` Right ()

    describe "the terms of a contract type" $ do
        let terms ts = AddedContractType (ContractType HType.ContractType newTerms Nothing ts OwnContracts)
            sound = term 420 (WhenCommitted (HasType commitments)) (Schedules (part 1 BeforeAdditions []))
        it "are accepted when sound" $
            check importer (terms [sound]) `shouldBe` Right ()
        it "name items of the journal" $ do
            check importer (terms [sound{trigger = WhenCommitted (HasUserType commitments nowhere)}]) `shouldBe` Left (Unknown (HType HType.CommitmentType) nowhere)
            check importer (terms [sound{effect = tax (Collector france Nothing) (1 % 5) TriggerProvider (Named nowhere)}]) `shouldBe` Left (Unknown agents nowhere)

    describe "an equivalence" $
        it "links two resource types of the journal" $ do
            check importer (DefinedEquivalence (Equivalence euro kilo 2 (instant 6 1))) `shouldBe` Right ()
            check importer (DefinedEquivalence (Equivalence euro nowhere 2 (instant 6 1))) `shouldBe` Left (Unknown resourceTypes nowhere)

    describe "the author of a message" $ do
        let by who = Message (Metadata UUID.nil 0 [] Requested who Nothing) (AddedAgent (Agent TType.Agent newcomer company))
        it "is an agent of the journal" $ do
            checkMessage importer (by (Just nowhere)) `shouldBe` Left (UnknownAuthor nowhere)
            checkMessage importer (by (Just soleil)) `shouldBe` Right ()
        it "may be the agent the fact itself adds, or not be given" $ do
            checkMessage importer (by (Just newcomer)) `shouldBe` Right ()
            checkMessage importer (by Nothing) `shouldBe` Right ()
        it "does not excuse the fact" $
            checkMessage importer (Message (Metadata UUID.nil 0 [] Requested (Just soleil) Nothing) (fulfils payGivre nowhere 100)) `shouldBe` Left (Unknown commitments nowhere)

    prop "answers about any fact after any others" $ \facts fact ->
        let answer = check (foldl' (flip apply) importer (facts :: [Payload])) fact
         in answer == answer

    describe "the sentence of a refusal" $
        it "names what is wrong, with the identifiers" $ do
            Rules.describe (Unknown (HType HType.AgentType) nowhere)
                `shouldBe` "This fact names the agent type 00000000-0000-0000-0000-0000000003e7, which is not in the journal. Add it first, or correct the identifier."
            Rules.describe (FulfilledInAnotherKind call2 kesar alphonso)
                `shouldBe` "The commitment 00000000-0000-0000-0000-00000000006d promises 00000000-0000-0000-0000-000000000016, and an event that fulfils it moves 00000000-0000-0000-0000-000000000017: an event fulfils a commitment with the resource it promises or, when it promises a type, with a thing of that type. Name the commitment the event answers, or have the event move what was promised."
            Rules.describe (FulfilledBeyondPromise call2 300)
                `shouldBe` "The commitment 00000000-0000-0000-0000-00000000006d would be fulfilled 300 beyond what it promises. Lower the quantity fulfilled, or take back an event that already fulfils it."

    describe "the status of an item" $ do
        let status u = Marked . Mark u
            waiting u s = s{Journal.statuses = Map.insert u (Born Proposed) s.statuses}
            proposed = waiting shipA importer
        it "is said of an event, a commitment or a contract of the journal, and of nothing else" $ do
            check importer (status (nth 9900) Validated) `shouldBe` Left (MarkedUnknown (nth 9900))
            check importer (status soleil Cancelled) `shouldBe` Left (NoStatus soleil agents)
        it "keeps what is proposed in the journal, and out of what the views count, with what it fulfils" $ do
            counted importer `shouldBe` importer
            Map.member shipA proposed.events `shouldBe` True
            Map.member shipA (counted proposed).events `shouldBe` False
            [e | Journal.FulfilmentKey e _ <- Map.keys (counted proposed).fulfilments, e == shipA] `shouldBe` []
            counted (apply (status shipA Validated) proposed) `shouldBe` apply (status shipA Validated) proposed
        it "leaves a debt open when its payment is only proposed or cancelled, and refuses a yes that would pay it twice" $ do
            let again = happened extra payment (givre, soleil) "10919.25" (of_ euro) (instant 6 13)
                whole = fulfils extra givreOwes (1091925 % 100)
            [() | Left (FulfilledBeyondPromise _ _) <- [check (importerWith [again]) whole]] `shouldBe` [()]
            check (waiting payGivre (importerWith [again])) whole `shouldBe` Right ()
            check (importerWith [status payGivre Cancelled, again]) whole `shouldBe` Right ()
            [u | Left (CannotCount u (FulfilledBeyondPromise _ _)) <- [check (importerWith [status payGivre Cancelled, again, whole]) (status payGivre Validated)]] `shouldBe` [payGivre]
        it "judges what is entered as proposed with everything that waits: the same payment proposed twice is refused" $ do
            let again = happened extra payment (givre, soleil) "10919.25" (of_ euro) (instant 6 13)
                whole = fulfils extra givreOwes (1091925 % 100)
                twice = waiting extra (waiting payGivre (importerWith [again]))
            check twice whole `shouldBe` Right ()
            [() | Left (FulfilledBeyondPromise _ _) <- [Rules.checkFrom twice Nothing (Just Proposed) whole]] `shouldBe` [()]
        it "refuses a yes to an event that fulfils a cancelled commitment" $
            check (waiting payGivre (importerWith [status givreOwes Cancelled])) (status payGivre Validated) `shouldBe` Left (FulfilsCancelled payGivre givreOwes)
        it "counts a commitment only with what it names: the one it is exchanged for, the volume it is made within" $ do
            let refusedVolume = waiting call1 (importerWith [status call1 Cancelled, status call2 Cancelled, status givreVolume Cancelled])
            Map.member givreOwes (counted refusedVolume).commitments `shouldBe` False
            check refusedVolume (status call1 Validated) `shouldBe` Left (NeedsWhatDoesNotCount call1 givreVolume)
        it "is the one its message says when an item is entered, and no message with a status says another" $ do
            let entering = Message (Metadata UUID.nil 0 [] Processed Nothing (Just Proposed))
                paidAgain = happened extra payment (givre, soleil) "5" (of_ euro) (instant 6 13)
            Map.lookup extra (record (entering paidAgain) importer).statuses `shouldBe` Just (Born Proposed)
            Map.lookup payGivre (record (entering (happened payGivre payment (givre, soleil) "10919.25" (of_ euro) (instant 6 12))) importer).statuses `shouldBe` Nothing
            Rules.checkFrom importer Nothing (Just Auto) (status shipA Cancelled) `shouldBe` Left SaysAStatus
        it "is asked again when an item is said again, unless that would change whether it counts" $ do
            let saidAgain born = record (Message (Metadata UUID.nil 9 [] Processed (Just soleil) (Just born)) (happened payGivre payment (givre, soleil) "2000" (of_ euro) (instant 6 12)))
                standing born answers = Map.lookup payGivre (saidAgain born (importerWith answers)).statuses
                validated = [status payGivre Validated]
                cancelled = [status payGivre Cancelled]
            standing Auto validated `shouldBe` Just (Born Auto)
            standing Auto [] `shouldBe` Just (Born Auto)
            standing Auto cancelled `shouldBe` Just (Answered Cancelled)
            standing Proposed validated `shouldBe` Just (Answered Validated)
            standing Proposed cancelled `shouldBe` Just (Born Proposed)
            Map.lookup payGivre (saidAgain Auto (waiting payGivre importer)).statuses `shouldBe` Just (Born Proposed)
            Map.lookup payGivre (record (Message (Metadata UUID.nil 9 [] Processed (Just soleil) (Just Auto)) (happened payGivre payment (givre, soleil) "10919.25" (of_ euro) (instant 6 12))) (importerWith validated)).statuses `shouldBe` Just (Answered Validated)
            Map.lookup payGivre (saidAgain Auto (importerWith validated)).entered `shouldBe` Just (Journal.Entered (Just soleil) 9)
        it "refuses what a message entered as proposed would change in what counts" $ do
            let proposing = Rules.checkFrom importer Nothing (Just Proposed)
            proposing (happened extra payment (givre, soleil) "5" (of_ euro) (instant 6 13)) `shouldBe` Right ()
            proposing (RemovedEvent shipA) `shouldBe` Left OnlyProposes
            proposing (fulfils payGivre givreOwes 1) `shouldBe` Left OnlyProposes
            Rules.checkFrom importer Nothing (Just Auto) (RemovedEvent extra) `shouldBe` check importer (RemovedEvent extra)
        it "refuses to stop counting what could not be taken back: a volume that calls are made within" $
            [u | Left (StillCounted u _) <- [check importer (status givreVolume Cancelled)]] `shouldBe` [givreVolume]
        it "is refused after what holds the item: its calls and its price for a volume, the payment of the tax a delivery made due" $ do
            Set.fromList (Rules.holding importer givreVolume) `shouldBe` Set.fromList [call1, call2, givreOwes]
            for_ taxOnFirstDelivery $ \owed -> do
                let paid = importerWith [taxPayment, fulfils extra owed.uuid 569.25]
                Rules.holding importer sale1 `shouldBe` []
                Rules.holding paid sale1 `shouldBe` [extra]
                Rules.holding (waiting extra paid) sale1 `shouldBe` []
            -- what does not count is held by nothing, and a contract is not held by the commitments its no takes with it
            Rules.holding (waiting givreVolume importer) givreVolume `shouldBe` []
            Rules.holding importer saleContract `shouldSatisfy` all (`Map.member` importer.events)
        it "is refused exactly when something holds the item, whatever the item, with the tax paid or not" $ do
            taxOnFirstDelivery `shouldSatisfy` isJust
            for_ [importer, Members.members, Association.association, importerWith (creditNote <> customerReturn), importerWith (foldMap (\owed -> [taxPayment, fulfils extra owed.uuid 569.25]) taxOnFirstDelivery)] $ \s -> do
                let marked = Map.keys s.events <> Map.keys s.commitments <> Map.keys s.contracts
                    says st u = let mark = status u Cancelled in apply mark st <$ check st mark
                    accepted u = isRight (foldM says s (carriedByNo s u))
                [u | u <- marked, accepted u /= null (Rules.holding s u)] `shouldBe` []
