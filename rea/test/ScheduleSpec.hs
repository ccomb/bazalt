{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

module ScheduleSpec (spec) where

import Commitment.Commitment (Commitment (within))
import ContractType.ContractType (ContractType (ContractType))
import ContractType.Term (Base (..), Creation (Creation), DueStep (..), Effect (..), Party (..), Reach (..), Share (Share), Trigger (..))
import Data.Ratio ((%))
import Data.Time.Calendar (Day)
import Data.UUID (UUID)
import Hierarchy.Type qualified as HType
import Importer
import Payload (Payload (AddedCommitment, AddedContractType, AddedResourceType))
import Rea.Calendar (dueDay)
import Rea.Due (Line (..), Way (..), seenBy, totals)
import Rea.Due qualified as Due (Total (..))
import Rea.Position (positions)
import Rea.Problem (Problem (Missing, NoEquivalence))
import Rea.Schedule (Origin (OnItsDate), Row (..), Schedule (..), schedule)
import Rea.Statement (Account (Account), statement)
import Rea.Statement qualified as Statement (Account (..))
import ResourceType.ResourceType (ResourceType (ResourceType))
import Scope (Scope (Anything, HasUserType))
import Test.Hspec

-- | What an agent pays and receives in euros, dollars and francs, per day and currency.
cash :: UUID -> [Row] -> [(Day, UUID, Way, Rational)]
cash agent rows = [(l.due, l.resourceType, l.way, l.amount) | l <- seenBy agent rows, l.resourceType `elem` [euro, dollar, franc]]

spec :: Spec
spec = do
    describe "the totals of rows" $ do
        let row (provider, receiver) amount settled = Row (day 7 1) provider receiver euro amount settled euro OnItsDate
            nets rows = [(t.provider, t.amount, t.settled, t.net) | t <- totals rows]
        it "add the lines of an invoice up and set its credit note against it" $
            nets [row (soleil, quai) 300 0, row (soleil, quai) 110.40 0, row (quai, soleil) 43.20 0]
                `shouldMatchList` [(soleil, 410.40, 0, 367.20), (quai, 43.20, 0, -367.20)]
        it "leave nothing to pay once the invoice is paid less its credit note" $
            nets [row (soleil, quai) 410.40 367.20, row (quai, soleil) 43.20 0]
                `shouldMatchList` [(soleil, 410.40, 367.20, 0), (quai, 43.20, 0, 0)]
    describe "the steps of a due date" $ do
        it "counts 45 days from the shipment" $
            dueDay [AddDays 45] (day 3 20) `shouldBe` day 5 4
        it "goes 30 days on, then to the 15th of the month" $ do
            dueDay [AddDays 30, NextDayOfMonth 15] (day 5 6) `shouldBe` day 6 15
            dueDay [AddDays 30, NextDayOfMonth 15] (day 5 20) `shouldBe` day 7 15
        it "goes to the end of the month, then 20 days on" $
            dueDay [EndOfMonth, AddDays 20] (day 5 6) `shouldBe` day 6 20
        it "stays on a day that is already the one asked for" $
            dueDay [NextDayOfMonth 15] (day 6 15) `shouldBe` day 6 15
        it "ends a month too short for the day asked on its last day" $
            dueDay [NextDayOfMonth 31] (day 4 10) `shouldBe` day 4 30
        it "passes the end of the year" $
            dueDay [NextDayOfMonth 5] (day 12 20) `shouldBe` succ (dueDay [AddDays 15] (day 12 20))

    describe "what falls due for the importer" $ do
        let book = schedule importer
        it "is computed without anything missing" $
            book.problems `shouldBe` []
        it "gives a problem and no row for a tax whose payment names an event the journal does not hold" $
            case [row.commitment | row <- book.rows, row.receiver == france] of
                [] -> expectationFailure "the case has taxes due to the State"
                due : _ -> do
                    let unpaid = schedule (importerWith [fulfils (nth 999) due 1])
                    unpaid.problems `shouldBe` [Missing events (nth 999)]
                    [row | row <- unpaid.rows, row.commitment == due] `shouldBe` []
        it "lists what Soleil Import pays and receives, per day and per currency" $
            cash soleil book.rows
                `shouldBe` [ (day 3 2, dollar, Provides, 7380)
                           , (day 4 24, euro, Provides, 2000)
                           , (day 5 4, dollar, Provides, 17220)
                           , (day 6 15, euro, Receives, 10919.25)
                           , (day 6 20, euro, Provides, 910.80)
                           , (day 7 1, euro, Provides, 410.40)
                           , (day 7 3, euro, Provides, 3300)
                           , -- the sale delivered in Switzerland with its tax, and its carriage with its own
                             (day 7 10, euro, Receives, 2052)
                           , (day 7 10, franc, Provides, 324.30)
                           , (day 7 15, euro, Receives, 6551.55)
                           , (day 7 20, euro, Provides, 181.50)
                           , (day 7 20, euro, Receives, 249.90)
                           , -- the Swiss taxes of June, in francs: 52 euros at 0.95, and 8.1 % of 300 francs
                             (day 7 20, franc, Provides, 49.40)
                           , (day 7 20, franc, Receives, 24.30)
                           , -- what Givre et Fils has not called yet, due with its volume
                             (day 9 30, euro, Receives, 4140)
                           ]
        it "has the keeper owe a credit note with its tax, and the importer give that tax back to the State" $
            [line | line@(due, _, _, _) <- cash soleil (schedule (importerWith creditNote)).rows, due `elem` [day 7 1, day 7 20]]
                `shouldBe` [ (day 7 1, euro, Provides, 410.40)
                           , (day 7 1, euro, Receives, 43.20)
                           , (day 7 20, euro, Provides, 188.70)
                           , (day 7 20, euro, Receives, 249.90)
                           , (day 7 20, franc, Provides, 49.40)
                           , (day 7 20, franc, Receives, 24.30)
                           ]
        it "keeps what needs no rate when a tax is owed in a resource type the day has no rate for" $ do
            -- a law on carried freight: a tenth more on the invoice, due ten days on, and as much owed to the State and by it, in pounds
            let pound = nth 996
                carried = WhenFulfilled (HasUserType events freightCarried)
                inPounds provider receiver = Creates (Creation taxOwed provider receiver (part (1 % 10) BeforeAdditions []) (Just pound) Anything)
                law =
                    [ term 990 carried (AddsToPrice (Share (1 % 10) cent))
                    , term 991 carried (Schedules (part 1 WithAdditions [AddDays 10]))
                    , term 992 carried (inPounds TriggerProvider (Named france))
                    , term 993 carried (inPounds (Named france) TriggerReceiver)
                    ]
                taxed =
                    importerWith
                        [ AddedResourceType (ResourceType HType.ResourceType pound Nothing)
                        , AddedContractType (ContractType HType.ContractType (nth 995) Nothing law EveryExchange)
                        ]
            (schedule taxed).problems `shouldBe` [NoEquivalence euro pound (day 3 25)]
            fst (positions taxed soleil france) `shouldBe` [NoEquivalence euro pound (day 3 25)]
            [(row.due, row.amount) | row <- (schedule taxed).rows, row.commitment == freightOwed] `shouldBe` [(day 4 4, 2200)]
        it "shows on 16 June that what is still to come starts on 20 June" $ do
            let mine = [row | row <- book.rows, soleil `elem` [row.provider, row.receiver], row.resourceType `elem` [euro, dollar, franc]]
            [row.due | row <- mine, row.settled < row.amount, row.due < day 6 20] `shouldBe` []
            [row.due | row <- mine, row.settled > 0, row.due >= day 6 20] `shouldBe` []

    describe "the statement of the importer with each of the others" $ do
        let accounts = snd (statement importer soleil)
            with partner = [a | a <- accounts, a.partner == partner]
        it "has what its customer owes and what it owes its customer: the volume with its taxes, and the purée" $
            -- partner, resource type, way, promised, settled, handed over beyond any promise
            with givre `shouldBe` [Account givre euro Receives 21610.80 10919.25 0, Account givre alphonso Provides 9000 7200 0]
        it "has what it owes the French State and what that State owes it" $
            with france `shouldBe` [Account france euro Provides 1092.30 0 0, Account france euro Receives 249.90 0 0]
        it "counts as handed over beyond any promise what fulfils a volume that its calls already take whole" $ do
            -- a third call takes the 1,800 kg left of the volume, and 100 kg more are delivered against the volume itself
            let beyond =
                    importerWith
                        [ AddedCommitment (promise (nth 951) call (soleil, givre) "1800" (of_ alphonso) (instant 6 1, instant 6 14)){within = Just givreVolume}
                        , happened (nth 952) foodSoldInFrance (soleil, givre) "100" (lot lotA) (instant 6 14)
                        , fulfils (nth 952) givreVolume 100
                        ]
            [a | a <- snd (statement beyond soleil), a.partner == givre, a.resourceType == alphonso]
                `shouldBe` [Account givre alphonso Provides 9000 7200 100]
        it "counts as handed over beyond any promise what a payment moves and assigns to nothing" $ do
            let tip = importerWith [happened (nth 950) payment (givre, soleil) "50" (of_ euro) (instant 6 13)]
            [a | a <- snd (statement tip soleil), a.partner == givre, a.resourceType == euro]
                `shouldBe` [Account givre euro Receives 21610.80 10919.25 50]
