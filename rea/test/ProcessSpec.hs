{-# LANGUAGE OverloadedRecordDot #-}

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
import Rea.State (State)
import ResourceType.Equivalence (Equivalence (Equivalence))
import Test.Hspec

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
        it "has nothing sold yet for the deal D2, which cost its purchase, its freight and its storage" $ do
            let deal2 = allSplit >>= \s -> summary s soleil euro d2
            (.sold) <$> deal2 `shouldBe` Right NothingProvided
            -- 3,000 dollars at 0.90, 200 of freight, 54 of storage and insurance
            (.cost) <$> deal2 `shouldBe` Right 2954
