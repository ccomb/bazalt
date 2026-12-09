{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

module ProcessSpec (spec) where

import Data.Ratio ((%))
import Data.UUID (UUID)
import Data.Word (Word32)
import Importer hiding (quantity)
import Payload (Payload (Reconciled, RemovedEquivalence))
import Process.Reconcile (Reconciliation (Reconciliation))
import Rea.Balance (Stocked (..))
import Rea.Problem (Problem (..))
import Rea.Process (At (..), Key (..), Margin (..), Sold (..), Summary (..), split, summary)
import Rea.Schedule (Row (..), Schedule (..), schedule)
import Rea.State (State)
import ResourceType.Equivalence (Equivalence (Equivalence))
import Test.Hspec
import Type (Type (..))
import Typed.Type qualified as TType

-- | By the weight the carrier had on board on the day of its invoice.
byWeight :: Key
byWeight = Key{holder = ocean, unit = kilo, roundedUp = False, at = OnDay (day 3 25)}

-- | By the pallets the warehouse keeper holds, a started pallet being a pallet.
byPallets :: At -> Key
byPallets at = Key{holder = quai, unit = pallet, roundedUp = True, at}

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
        it "says so when the holder had nothing on that day" $
            split importer (byPallets (OnDay (day 3 25))) (line 0) `shouldBe` Left (NothingHeld quai (day 3 25))
        it "refuses to split by a lot that two deals take: what is held of it is not held for one of them" $
            split (importerWith [Reconciled (Reconciliation 6000 shipA d2)]) byWeight freightDone `shouldBe` Left (SharedLot lotA)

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
        it "has nothing sold yet for the deal D2, which cost its purchase, its freight and its storage" $ do
            let deal2 = allSplit >>= \s -> summary s soleil euro d2
            (.sold) <$> deal2 `shouldBe` Right NothingProvided
            -- 3,000 dollars at 0.90, 200 of freight, 54 of storage and insurance
            (.cost) <$> deal2 `shouldBe` Right 2954
