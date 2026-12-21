{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

module ProcessSpec (spec) where

import Data.Bifunctor (bimap)
import Data.Ratio ((%))
import Data.Text qualified as T
import Data.UUID (UUID)
import Data.Word (Word32)
import EventType.EventType (Transfer (RightsBack))
import Expression (Expression (Leaf))
import Expression.Observable (Observable (Constant))
import Flow (Flow (ResourceFlow))
import Group.Group (Group (Group))
import Group.Link qualified as GroupLink
import GroupType.GroupType (GroupType (GroupType))
import Hierarchy.Type qualified as HType
import Importer hiding (quantity)
import Payload (Payload (AddedGroupType, AddedResource, AddedValue, DefinedGroup, Grouped, Reconciled, RemovedEquivalence))
import Process.Reconcile (Reconciliation (Reconciliation))
import Rea.Balance (Stocked (..))
import Rea.Eval (EvalError (NotANumber))
import Rea.Problem (Problem (..))
import Rea.Process (At (..), By (..), Key (..), Margin (..), Piece (event), Sold (..), Summary (..), split, summaries, summary)
import Rea.Schedule (Row (..), Schedule (..), schedule)
import Rea.State (State, apply)
import Resource.Resource (Resource (Resource))
import ResourceType.Equivalence (Equivalence (Equivalence))
import Scope (Scope (HasType))
import Test.Hspec
import Tree (TreeType (Flat))
import Type (Type (..))
import Typed.Type qualified as TType
import Value.Value (Value (Value))

-- | By the weight the carrier had on board on the day of its invoice.
byWeight :: Key
byWeight = Key{by = HeldBy ocean, unit = kilo, roundedUp = False, at = OnDay (day 3 25), among = Nothing}

-- | By the pallets the warehouse keeper holds, a started pallet being a pallet.
byPallets :: At -> Key
byPallets at = Key{by = HeldBy quai, unit = pallet, roundedUp = True, at, among = Nothing}

line :: Word32 -> UUID
line n = let (_, _, done) = storageLine n in done

-- | Every cost of the case with the key its invoice line follows.
costs :: [(Key, UUID)]
costs =
    [ (byWeight, freightDone)
    , (byPallets (OnDay (day 5 4)), line 0)
    , (byPallets (OnDay (day 5 11)), line 1)
    , (byPallets (OnDay (day 5 18)), line 2)
    , (byPallets (OnDay (day 5 25)), line 3)
    , (byPallets (PeakBetween (day 5 1) (day 5 31)), line 4)
    ]

-- | The journal once every cost is split and the splits are written.
allSplit :: Either Problem State
allSplit = importerWith . map Reconciled . concat <$> traverse (uncurry (split importer)) costs

spec :: Spec
spec = do
    describe "the split of a shared cost" $ do
        it "splits the freight by the weight on board: nine tenths and one tenth" $
            split importer byWeight freightDone
                `shouldBe` Right [Reconciliation (9 % 10) freightDone d1, Reconciliation (1 % 10) freightDone d2]
        it "splits a week of storage by the pallets of each lot on the Monday count" $ do
            split importer (byPallets (OnDay (day 5 4))) (line 0) `shouldBe` Right [Reconciliation 20 (line 0) d1, Reconciliation 3 (line 0) d2]
            split importer (byPallets (OnDay (day 5 11))) (line 1) `shouldBe` Right [Reconciliation 15 (line 1) d1, Reconciliation 3 (line 1) d2]
            split importer (byPallets (OnDay (day 5 25))) (line 3) `shouldBe` Right [Reconciliation 12 (line 3) d1, Reconciliation 3 (line 3) d2]
        it "splits the insurance by the highest count of each lot over the month" $
            split importer (byPallets (PeakBetween (day 5 1) (day 5 31))) (line 4)
                `shouldBe` Right [Reconciliation 20 (line 4) d1, Reconciliation 3 (line 4) d2]
        it "names the equivalence a lot lacks instead of counting the lot as zero" $
            split (importerWith [RemovedEquivalence (Equivalence pallet kesar 900 (instant 1 1))]) (byPallets (OnDay (day 5 4))) (line 0)
                `shouldBe` Left (NoEquivalence kesar pallet (day 5 4))
        it "asks no equivalence of a lot the holder has nothing of" $
            split
                ( importerWith
                    [ RemovedEquivalence (Equivalence pallet kesar 900 (instant 1 1))
                    , happened (nth 9001) goodsHandOver (quai, givre) "2000" (lot lotK) (instant 5 1)
                    ]
                )
                (byPallets (OnDay (day 5 4)))
                (line 0)
                `shouldBe` Right [Reconciliation 23 (line 0) d1]
        it "says so when the holder had nothing on that day" $
            split importer (byPallets (OnDay (day 3 25))) (line 0) `shouldBe` Left (NothingHeld quai (day 3 25))
        it "refuses to split by a lot that two deals take: what is held of it is not held for one of them" $
            split (importerWith [Reconciled (Reconciliation 6000 shipA d2)]) byWeight freightDone `shouldBe` Left (SharedLot lotA)

        it "splits the 23 pallets of a week by a figure of the lots, counted once for a lot entered again under another type, and asks nothing of a lot the key leaves out" $ do
            let counted item written = AddedValue (Value (TType TType.Resource) item "Counted" (Leaf (Constant written)) (instant 5 4))
                byFigure among = Key{by = Figure "Counted", unit = kilo, roundedUp = False, at = OnDay (day 5 4), among}
                again = Resource TType.Resource lotA kesar 18000
                stated =
                    [ counted lotA "6000"
                    , counted lotK "2000"
                    , AddedResource again
                    , happened (nth 9310) goodsHandOver (ratna, ocean) "100" (ResourceFlow again) (instant 3 21)
                    , Reconciled (Reconciliation 100 (nth 9310) d1)
                    ]
                stray = nth 9302
                unread = [AddedResource (Resource TType.Resource stray alphonso 500), counted stray "about a pallet"]
            split (importerWith stated) (byFigure Nothing) (line 0) `shouldBe` Right [Reconciliation (69 % 4) (line 0) d1, Reconciliation (23 % 4) (line 0) d2]
            split (importerWith (stated <> unread)) (byFigure Nothing) (line 0) `shouldBe` Left (NoFigure "Counted" stray (NotANumber "about a pallet"))
            split (importerWith (stated <> unread)) (byFigure (Just lotK)) (line 0) `shouldBe` Right [Reconciliation 23 (line 0) d2]

        it "splits the freight of one container among its lots only, where the carrier has those of another on board the same day" $ do
            let container = nth 9301
                loaded since = importerWith [AddedGroupType (GroupType HType.GroupType (nth 9300) Nothing False Flat), DefinedGroup (Group TType.Group container (nth 9300) Nothing (HasType (TType TType.Resource))), Grouped (GroupLink.Link (TType TType.Resource) lotA container since)]
                among u = byWeight{among = Just u}
            split (loaded 0) (among container) freightDone `shouldBe` Right [Reconciliation 1 freightDone d1]
            -- the lot itself, or its resource type, keeps the same lots as a group that holds it
            split importer (among lotA) freightDone `shouldBe` Right [Reconciliation 1 freightDone d1]
            split importer (among kesar) freightDone `shouldBe` Right [Reconciliation 1 freightDone d2]
            -- a lot put in the group after the day counted is not in it on that day
            split (loaded (instant 4 1)) (among container) freightDone `shouldBe` Left (NothingAmong ocean container (day 3 25))
            split importer (among (nth 9399)) freightDone `shouldBe` Left (AmongNothing (nth 9399))
            -- a lot two deals take refuses the split only when the split counts it
            split (importerWith [Reconciled (Reconciliation 6000 shipA d2)]) (among kesar) freightDone `shouldBe` Right [Reconciliation 1 freightDone d2]

        it "refuses to split by a lot the holder has and no process took, which would bear none of the cost" $ do
            let stray = nth 9302
                aboard = importerWith [AddedResource (Resource TType.Resource stray kesar 500), happened (nth 9303) goodsHandOver (ratna, ocean) "500" (ResourceFlow (Resource TType.Resource stray kesar 500)) (instant 3 20)]
            split aboard byWeight freightDone `shouldBe` Left (HeldInNoProcess ocean stray (day 3 25))
            -- split among lots it is not one of, the stray lot is not asked about
            split aboard byWeight{among = Just lotA} freightDone `shouldBe` Right [Reconciliation 1 freightDone d1]

    describe "the deal D1 of the importer, in euros" $ do
        let deal1 = allSplit >>= \s -> summary s soleil euro d1
        it "costs the purchase at the rate of the shipment day, the freight and the storage" $
            (.cost) <$> deal1 `shouldBe` Right 21528
        it "brings in the two deliveries, before tax" $
            (.revenue) <$> deal1 `shouldBe` Right 16560
        it "gives the cost per kg and the margin on what was sold" $
            (.sold) <$> deal1
                `shouldBe` Right
                    ( Sold
                        Margin
                            { stocked = Lot lotA alphonso
                            , bought = 18000
                            , unitCost = 1196 % 1000
                            , quantity = 7200
                            , costOfSold = 8611.20
                            , margin = 7948.80
                            }
                    )
        it "is listed with the other deal the importer took part in, under their type or under none" $ do
            let listed type_ = fmap (map (fmap (.cost))) <$> (allSplit >>= \s -> summaries s soleil euro type_)
            listed Nothing `shouldBe` Right ([], [(d1, 21528), (d2, 2954)])
            listed (Just deal) `shouldBe` listed Nothing
            listed (Just d1) `shouldBe` Left (Missing (HType HType.ProcessType) d1)
        it "is listed apart, with what is missing, when it cannot be summed up" $ do
            let more = nth 9002
                partly = [happened more goodsHandOver (soleil, givre) "100" (lot lotA) (instant 6 20), Reconciled (Reconciliation 100 more d1)]
            bimap (map fst) (map fst) <$> summaries (importerWith partly) soleil euro Nothing `shouldBe` Right ([d1], [d2])
        it "names a deal or an agent the journal does not hold instead of answering zero" $ do
            (.cost) <$> summary importer soleil euro (nth 999) `shouldBe` Left (Missing (TType TType.Process) (nth 999))
            (.cost) <$> summary importer d1 euro soleil `shouldBe` Left (Missing agents d1)
        it "leaves out a hand-over of the deal the agent takes no part in" $
            -- the purchase alone: 21,600 dollars at 0.90
            (.cost) <$> summary (importerWith [Reconciled (Reconciliation 4500 out1 d1)]) soleil euro d1 `shouldBe` Right 19440
        it "gives no margin when another lot came in than the one sold" $
            (.sold) <$> summary (importerWith [Reconciled (Reconciliation 2000 shipK d1)]) soleil euro d1
                `shouldBe` Right (OtherLotsReceived [Lot lotK kesar])
        it "says so when an event fulfils commitments for less than it moved" $ do
            let more = nth 998
                partly =
                    [ happened more goodsBoughtAbroad (ratna, soleil) "100" (lot lotA) (instant 3 21)
                    , fulfils more orderA 40
                    , Reconciled (Reconciliation 100 more d1)
                    ]
            (.cost) <$> summary (importerWith partly) soleil euro d1 `shouldBe` Left (NotWhollyAssigned more 100 40)
        it "says nothing is promised in return for a tax payment that a deal takes" $
            case [row.commitment | row <- (schedule importer).rows, row.receiver == france] of
                [] -> expectationFailure "the case has taxes due to the State"
                due : _ -> do
                    let paid = nth 997
                        taken =
                            [ happened paid payment (soleil, france) "10" (of_ euro) (instant 6 20)
                            , fulfils paid due 10
                            , Reconciled (Reconciliation 10 paid d1)
                            ]
                    (.cost) <$> summary (importerWith taken) soleil euro d1 `shouldBe` Left (NoReturn due)
    describe "what a deal hands back or is handed back, said by the type of the event" $ do
        let with more = allSplit >>= \s -> summary (foldl' (flip apply) s more) soleil euro d1
            -- Soleil Import hands a thing back to its grower, which owes an amount in euros in return
            handedBack thing howMany amount =
                let (goodsReturned, back, owedBack, done) = (nth 960, nth 961, nth 962, nth 963)
                    quantity = T.pack (show (howMany :: Integer))
                 in [eventType goodsReturned (Just rightsHandOver) RightsBack]
                        <> exchange
                            purchaseContract
                            (promise back goodsOrder (soleil, ratna) quantity thing (instant 5 28, instant 5 28))
                            (promise owedBack moneyOwed (ratna, soleil) amount (of_ euro) (instant 5 28, instant 6 28))
                        <> [ happened done goodsReturned (soleil, ratna) quantity thing (instant 5 28)
                           , fulfils done back (fromInteger howMany)
                           , Reconciled (Reconciliation (fromInteger howMany) done d1)
                           ]
            afterCredit = Sold Margin{stocked = Lot lotA alphonso, bought = 18000, unitCost = 1194 % 1000, quantity = 7200, costOfSold = 8596.80, margin = 7963.20}
        it "takes a credit note for what it is: storage handed back to the keeper lowers the cost, and is no sale" $ do
            map (.event) . (.givenBack) <$> with creditNote `shouldBe` Right [credited]
            (.cost) <$> with creditNote `shouldBe` Right 21492
            (.revenue) <$> with creditNote `shouldBe` Right 16560
            (.sold) <$> with creditNote `shouldBe` Right afterCredit
        it "lowers the cost all the same when the credit names a service the deal never received" $ do
            (.cost) <$> with (creditFor roadFreight) `shouldBe` Right 21492
            (.sold) <$> with (creditFor roadFreight) `shouldBe` Right afterCredit
        it "takes goods a customer returns off what was sold, and leaves its other sales what they were" $ do
            map (.event) . (.provided) <$> with customerReturn `shouldBe` Right [sale1, sale2]
            map (.event) . (.takenBack) <$> with customerReturn `shouldBe` Right [cameBack]
            (.cost) <$> with customerReturn `shouldBe` Right 21528
            (.revenue) <$> with customerReturn `shouldBe` Right 16330
            (.sold) <$> with customerReturn
                `shouldBe` Right (Sold Margin{stocked = Lot lotA alphonso, bought = 18000, unitCost = 1196 % 1000, quantity = 7100, costOfSold = 8491.60, margin = 7838.40})
        it "takes for a sale a lot sold to who had supplied it, when the type of the event does not say it hands back" $ do
            let (given, owed, soldBack) = (nth 980, nth 981, nth 982)
                resold =
                    exchange
                        purchaseContract
                        (promise given goodsOrder (soleil, ratna) "100" (of_ alphonso) (instant 5 27, instant 5 27))
                        (promise owed moneyOwed (ratna, soleil) "250" (of_ euro) (instant 5 27, instant 6 27))
                        <> [ happened soldBack rightsHandOver (soleil, ratna) "100" (lot lotA) (instant 5 27)
                           , fulfils soldBack given 100
                           , Reconciled (Reconciliation 100 soldBack d1)
                           ]
            (.givenBack) <$> with resold `shouldBe` Right []
            (.cost) <$> with resold `shouldBe` Right 21528
            (.revenue) <$> with resold `shouldBe` Right 16810
            (.sold) <$> with resold
                `shouldBe` Right (Sold Margin{stocked = Lot lotA alphonso, bought = 18000, unitCost = 1196 % 1000, quantity = 7300, costOfSold = 8730.80, margin = 8079.20})
        it "leaves the lot whole when a credit only lowers its price and names a type, not the lot" $ do
            (.sold) <$> with (handedBack (of_ alphonso) 1 "540")
                `shouldBe` Right (Sold Margin{stocked = Lot lotA alphonso, bought = 18000, unitCost = 1166 % 1000, quantity = 7200, costOfSold = 8395.20, margin = 8164.80})
        it "does not count as a lot of the deal one that went back whole to its supplier" $ do
            let (given, owed, cameIn) = (nth 970, nth 971, nth 972)
                secondLot =
                    exchange
                        purchaseContract
                        (promise given goodsOrder (ratna, soleil) "2000" (of_ kesar) (instant 5 1, instant 5 1))
                        (promise owed moneyOwed (soleil, ratna) "4000" (of_ euro) (instant 5 1, instant 6 1))
                        <> [ happened cameIn rightsHandOver (ratna, soleil) "2000" (lot lotK) (instant 5 1)
                           , fulfils cameIn given 2000
                           , Reconciled (Reconciliation 2000 cameIn d1)
                           ]
            (.sold) <$> with secondLot `shouldBe` Right (OtherLotsReceived [Lot lotK kesar])
            (.sold) <$> with (secondLot <> handedBack (lot lotK) 2000 "4000")
                `shouldBe` Right (Sold Margin{stocked = Lot lotA alphonso, bought = 18000, unitCost = 1196 % 1000, quantity = 7200, costOfSold = 8611.20, margin = 7948.80})
        it "has no cost to set against a lot handed back for more than came in" $
            (.sold) <$> with (handedBack (lot lotA) 18100 "21708") `shouldBe` Right (NeverReceived (Lot lotA alphonso))
        it "has nothing sold in the end when all that went out came back" $ do
            let (back, owedBack, all') = (nth 983, nth 984, nth 985)
                everything =
                    exchange
                        saleContract
                        (promise back goodsOrder (givre, soleil) "7200" (of_ alphonso) (instant 5 25, instant 5 25))
                        (promise owedBack moneyOwed (soleil, givre) "16560" (of_ euro) (instant 5 25, instant 6 25))
                        <> [ happened all' foodReturnedInFrance (givre, soleil) "7200" (lot lotA) (instant 5 25)
                           , fulfils all' back 7200
                           , Reconciled (Reconciliation 7200 all' d1)
                           ]
            (.revenue) <$> with everything `shouldBe` Right 0
            (.sold) <$> with everything `shouldBe` Right NothingProvided
        it "has nothing sold yet for the deal D2, which cost its purchase, its freight and its storage" $ do
            let deal2 = allSplit >>= \s -> summary s soleil euro d2
            (.sold) <$> deal2 `shouldBe` Right NothingProvided
            -- 3,000 dollars at 0.90, 200 of freight, 54 of storage and insurance
            (.cost) <$> deal2 `shouldBe` Right 2954
