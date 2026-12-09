module BalanceSpec (spec) where

import Data.Map.Strict qualified as Map
import Importer
import Payload (Payload (DefinedEquivalence, RemovedEquivalence))
import Rea.Balance (Balance (..), Stocked (..), balances)
import Rea.Equivalence (convert)
import Rea.Past (asOf)
import Rea.Problem (Problem (..))
import ResourceType.Equivalence (Equivalence (Equivalence))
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
    it "names the equivalence that is missing instead of counting zero" $
        convert (importerWith [RemovedEquivalence (Equivalence pallet kesar 900 (instant 1 1))]) (day 5 31) kesar pallet 2000
            `shouldBe` Left (NoEquivalence kesar pallet (day 5 31))
