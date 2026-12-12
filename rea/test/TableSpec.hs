{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

module TableSpec (spec) where

import Configuration.Table (Rows (..), ScheduleColumn (..), ScheduleRows (..), ScheduleShown (..), Side (..), Table (..))
import Data.Containers.ListUtils (nubOrd)
import Data.UUID (UUID)
import Importer
import Rea.Problem (Problem (KeptByNothing, Missing))
import Rea.Table (Cell (..), Gathered (..), Sheet (..), sheet)
import Test.Hspec
import Type (Type (..))
import Typed.Type qualified as TType

-- | What falls due in euros, party by party, with what is left of it.
inEuros :: Maybe Side -> Maybe UUID -> Table
inEuros side partnerWithin =
    Table (nth 9100) "À payer" . FromSchedule $
        ScheduleRows
            { side
            , partnerWithin
            , resourceTypeWithin = Just euro
            , shown = [ScheduleShown Partner "Fournisseur", ScheduleShown Remaining "Reste dû"]
            , gatheredBy = Just Partner
            }

-- | The parties a table gathers its rows by, read for the importer.
parties :: Table -> Either Problem [Maybe Cell]
parties = fmap (map (.by) . (.gathered)) . sheet importer (day 6 30) soleil

party :: UUID -> Maybe Cell
party = Just . Names (TType TType.Agent)

spec :: Spec
spec = describe "a table of what the importer has to pay in euros" $ do
    it "shows its columns under the headings of the client" $
        (.headings) <$> sheet importer (day 6 30) soleil (inEuros (Just Provides) Nothing) `shouldBe` Right ["Fournisseur", "Reste dû"]
    it "gathers by the other party, each once, and never by the importer itself" $ do
        let gathered = parties (inEuros (Just Provides) Nothing)
        gathered `shouldBe` nubOrd <$> gathered
        elem (party soleil) <$> gathered `shouldBe` Right False
    it "keeps the companies only when asked, and leaves the State out" $ do
        elem (party france) <$> parties (inEuros (Just Provides) Nothing) `shouldBe` Right True
        elem (party france) <$> parties (inEuros (Just Provides) (Just company)) `shouldBe` Right False
    it "totals euros only, one total per column that counts" $
        concatMap (.totals) . (.gathered) <$> sheet importer (day 6 30) soleil (inEuros (Just Provides) Nothing)
            `shouldSatisfy` either (const False) (\totals -> not (null totals) && all (\column -> null column || map fst column == [euro]) totals)
    it "totals nothing when it keeps both what is paid and what is received: the two do not add up" $
        concatMap (.totals) . (.gathered) <$> sheet importer (day 6 30) soleil (inEuros Nothing Nothing) `shouldSatisfy` either (const False) (all null)
    it "says so when what it keeps its rows by is not in the journal, instead of showing an empty table" $
        parties (inEuros (Just Provides) (Just (nth 9999))) `shouldBe` Left (KeptByNothing (nth 9999))
    it "names an agent the journal does not hold instead of showing an empty table" $
        (.headings) <$> sheet importer (day 6 30) euro (inEuros Nothing Nothing) `shouldBe` Left (Missing agents euro)
