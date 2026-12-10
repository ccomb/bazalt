module BalanceSpec (spec) where

import Data.Map.Strict qualified as Map
import Hierarchy.Type qualified as HType
import Importer
import Payload (Payload (AddedResourceType, DefinedEquivalence, RemovedEquivalence))
import Rea.Balance (Balance (..), Moved (..), Stocked (..), balances, movedBetween)
import Rea.Equivalence (convert)
import Rea.Past (asOf)
import Rea.Problem (Problem (..))
import ResourceType.Equivalence (Equivalence (Equivalence))
import ResourceType.ResourceType (ResourceType (ResourceType))
import Test.Hspec

spec :: Spec
spec = describe "the stock of the importer on 31 May" $ do
    let (problems, stock) = balances (asOf (day 5 31) importer)
        of_' agent what = Map.lookup (agent, what) stock
        a01 = Lot lotA alphonso
        k01 = Lot lotK kesar
    it "is counted without anything missing" $
        problems `shouldBe` []
    it "gives Soleil Import what it owns of each lot, and nothing in its hands" $ do
        of_' soleil a01 `shouldBe` Just (Balance 10800 0)
        of_' soleil k01 `shouldBe` Just (Balance 2000 0)
    it "puts both lots in the hands of the warehouse keeper, who owns none" $ do
        of_' quai a01 `shouldBe` Just (Balance 0 10800)
        of_' quai k01 `shouldBe` Just (Balance 0 2000)
    it "leaves nothing with the carrier once the container has arrived" $
        of_' ocean a01 `shouldBe` Just (Balance 0 0)
    it "counts 12 pallets of the first lot and 3 started pallets of the second" $ do
        convert importer (day 5 31) alphonso pallet 10800 `shouldBe` Right 12
        (ceiling <$> convert importer (day 5 31) kesar pallet 2000) `shouldBe` Right (3 :: Integer)
    it "turns dollars into euros at the last rate observed by that day" $ do
        convert importer (day 3 3) dollar euro 100 `shouldBe` Right 92
        convert importer (day 3 20) dollar euro 100 `shouldBe` Right 90
        convert importer (day 3 1) dollar euro 100 `shouldBe` Left (NoEquivalence dollar euro (day 3 1))
    it "turns euros into Swiss francs from 1 June on, and not before" $ do
        convert importer (day 6 10) euro franc 52 `shouldBe` Right 49.40
        convert importer (day 5 31) euro franc 52 `shouldBe` Left (NoEquivalence euro franc (day 5 31))
    it "reads the latest rate between two resource types, whichever way it was said" $ do
        let since1June = importerWith [DefinedEquivalence (Equivalence euro dollar (5 / 4) (instant 6 1))]
        convert since1June (day 5 31) dollar euro 100 `shouldBe` Right 91
        convert since1June (day 6 10) dollar euro 100 `shouldBe` Right 80
        convert since1June (day 6 10) euro dollar 100 `shouldBe` Right 125
    it "counts in pallets a purée that has no pallet of its own, with the pallet of the type above it" $ do
        -- the case names no type above the purées, and no pallet of 800 kg: both are chosen here
        let purée = nth 985
            under u = AddedResourceType (ResourceType HType.ResourceType u (Just purée))
            s = importerWith ([AddedResourceType (ResourceType HType.ResourceType purée Nothing), DefinedEquivalence (Equivalence pallet purée 800 (instant 1 1))] <> map under [alphonso, apricot])
        convert s (day 5 31) apricot pallet 1600 `shouldBe` Right 2
        convert s (day 5 31) pallet apricot 2 `shouldBe` Right 1600
        -- the purée that has its own pallet of 900 kg keeps it
        convert s (day 5 31) alphonso pallet 10800 `shouldBe` Right 12
        -- two purées under the same type are not worth each other for that
        convert s (day 5 31) apricot alphonso 1 `shouldBe` Left (NoEquivalence apricot alphonso (day 5 31))
        -- and the pallet above says nothing before the day it holds from
        convert (importerWith [AddedResourceType (ResourceType HType.ResourceType purée Nothing), under apricot, DefinedEquivalence (Equivalence pallet purée 800 (instant 6 1))]) (day 5 31) apricot pallet 1600
            `shouldBe` Left (NoEquivalence apricot pallet (day 5 31))
    it "reads the same equivalence whichever way the question is asked, and reports two that are as near" $ do
        -- the case names no type above the purées and no smaller pallet: both are chosen here
        let (purée, smallPallet) = (nth 985, nth 986)
            crossed =
                [ AddedResourceType (ResourceType HType.ResourceType purée Nothing)
                , AddedResourceType (ResourceType HType.ResourceType alphonso (Just purée))
                , AddedResourceType (ResourceType HType.ResourceType smallPallet (Just pallet))
                , DefinedEquivalence (Equivalence smallPallet purée 700 (instant 1 1))
                ]
        -- a small pallet of purée is 700 kg, a pallet of alphonso is 900 kg: nothing says which one a small pallet of alphonso follows
        convert (importerWith crossed) (day 5 31) smallPallet alphonso 3 `shouldBe` Left (AmbiguousEquivalence smallPallet alphonso (day 5 31))
        convert (importerWith crossed) (day 5 31) alphonso smallPallet 2100 `shouldBe` Left (AmbiguousEquivalence alphonso smallPallet (day 5 31))
        -- one of the two said later is not picked either: a later day only replaces an equivalence between the same two types
        let later = importerWith (crossed <> [DefinedEquivalence (Equivalence smallPallet purée 720 (instant 2 1))])
        convert later (day 5 31) smallPallet alphonso 3 `shouldBe` Left (AmbiguousEquivalence smallPallet alphonso (day 5 31))
        convert later (day 5 31) alphonso smallPallet 2100 `shouldBe` Left (AmbiguousEquivalence alphonso smallPallet (day 5 31))
        -- said of the two types themselves, it is read both ways
        let said = importerWith (crossed <> [DefinedEquivalence (Equivalence smallPallet alphonso 750 (instant 1 1))])
        convert said (day 5 31) smallPallet alphonso 3 `shouldBe` Right 2250
        convert said (day 5 31) alphonso smallPallet 2250 `shouldBe` Right 3
    it "names the equivalence that is missing instead of counting zero" $
        convert (importerWith [RemovedEquivalence (Equivalence pallet kesar 900 (instant 1 1))]) (day 5 31) kesar pallet 2000
            `shouldBe` Left (NoEquivalence kesar pallet (day 5 31))
    it "tells what was received from what was handed over, where the stock only keeps the difference" $ do
        let (uncounted, moved) = movedBetween importer (day 1 1) (day 5 31)
            sold = Map.lookup (soleil, alphonso) moved
        uncounted `shouldBe` []
        -- the whole lot bought, and what was delivered of it by 31 May
        sold `shouldBe` Just (Moved 18000 7200)
        -- the keeper holds the lots and owns none: nothing of them counts for it
        Map.lookup (quai, alphonso) moved `shouldBe` Nothing
        -- a period with no event has nothing to tell
        snd (movedBetween importer (day 1 1) (day 1 31)) `shouldBe` Map.empty
