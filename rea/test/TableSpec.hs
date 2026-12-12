{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

module TableSpec (spec) where

import Commitment.Commitment (Commitment (within))
import Configuration.Table (Asked (..), FollowUpRows (..), FollowUpShown (..), Rows (..), ScheduleColumn (..), ScheduleRows (..), ScheduleShown (..), Side (..), Table (..))
import Configuration.Table.FollowUpColumn qualified as Follow
import Data.Containers.ListUtils (nubOrd)
import Data.UUID (UUID)
import Importer
import Payload (Payload (AddedCommitment))
import Rea.Problem (Problem (KeptByNothing, Missing, ReadWithNothing, ReadWithTooMuch))
import Rea.Table (Cell (..), Gathered (..), Sheet (..), readWithContract, sheet)
import Test.Hspec
import Type (Type (..))
import Typed.Type qualified as TType

-- | What falls due in euros, party by party, with what is left of it.
inEuros :: Maybe Side -> Maybe UUID -> Table
inEuros side partnerWithin =
    Table (nth 9100) "À payer" . FromSchedule $
        ScheduleRows side partnerWithin (Just euro) [ScheduleShown Partner "Fournisseur", ScheduleShown Remaining "Reste dû"] (Just Partner)

-- | The parties a table gathers its rows by, read for the importer.
parties :: Table -> Either Problem [Maybe Cell]
parties = fmap (map (.by) . (.gathered)) . sheet importer (day 6 30) soleil Nothing

party :: UUID -> Maybe Cell
party = Just . Names (TType TType.Agent)

-- | Where the deliveries the importer promised stand: what is promised and what is left to call.
promised :: Asked -> Table
promised contract =
    Table (nth 9101) "Volumes" . FromFollowUps $
        FollowUpRows contract (Just Provides) [FollowUpShown Follow.Partner "Client", FollowUpShown Follow.Promised "Promis", FollowUpShown Follow.LeftToCall "Reste à appeler"] Nothing

-- | The rows of a table read for the importer, with the value its reader gives.
rowsOf :: Maybe UUID -> Table -> Either Problem [[Cell]]
rowsOf given = fmap (concatMap (.rows) . (.gathered)) . sheet importer (day 6 30) soleil given

spec :: Spec
spec = do
    describe "a table of where the promises of the importer stand" $ do
        let standing = [party givre, Just (Counts 9000 alphonso), Just (Counts 1800 alphonso)]
        it "follows the clauses of the contract its reader gives: the volume of that customer, with what is left to call" $
            map (map Just) <$> rowsOf (Just saleContract) (promised AtReading) `shouldBe` Right [standing]
        it "follows the same clauses when the table fixes the contract" $
            rowsOf Nothing (promised (Fixed saleContract)) `shouldBe` rowsOf (Just saleContract) (promised AtReading)
        it "follows every promise of the importer when it names no contract: that volume is one of them" $
            elem standing . map (map Just) <$> rowsOf Nothing (promised Every) `shouldBe` Right True
        it "is not read without the contract it follows, nor with one it does not take" $ do
            rowsOf Nothing (promised AtReading) `shouldBe` Left ReadWithNothing
            rowsOf (Just saleContract) (promised Every) `shouldBe` Left ReadWithTooMuch
            rowsOf (Just saleContract) (promised (Fixed saleContract)) `shouldBe` Left ReadWithTooMuch
            rowsOf (Just saleContract) (inEuros Nothing Nothing) `shouldBe` Left ReadWithTooMuch
        it "says a contract the journal does not hold instead of showing an empty table" $
            rowsOf (Just euro) (promised AtReading) `shouldBe` Left (Missing (TType TType.Contract) euro)
        it "follows a volume for the party to one of its calls only: with no partner, and left out with its reason when one way is kept" $ do
            let s = importerWith [AddedCommitment (promise (nth 9200) call (soleil, glaces) "100" (of_ alphonso) (instant 5 1, instant 5 30)){within = Just givreVolume}]
                read_ side = sheet s (day 6 30) glaces Nothing (Table (nth 9102) "Suivi" (FromFollowUps (FollowUpRows Every side [FollowUpShown Follow.Partner "Partie", FollowUpShown Follow.Promised "Promis"] Nothing)))
                listed = elem [Blank, Counts 9000 alphonso] . concatMap (.rows) . (.gathered)
                named = map (\(_, u, _) -> u) . (.unread)
            (\computed -> (listed computed, named computed)) <$> read_ Nothing `shouldBe` Right (True, [])
            (\computed -> (listed computed, named computed)) <$> read_ (Just Receives) `shouldBe` Right (False, [givreVolume])
        it "tells which tables are read with a contract" $
            map readWithContract [promised AtReading, promised Every, promised (Fixed saleContract), inEuros Nothing Nothing] `shouldBe` [True, False, False, False]
    describe "a table of what the importer has to pay in euros" $ do
        it "shows its columns under the headings of the client" $
            (.headings) <$> sheet importer (day 6 30) soleil Nothing (inEuros (Just Provides) Nothing) `shouldBe` Right ["Fournisseur", "Reste dû"]
        it "gathers by the other party, each once, and never by the importer itself" $ do
            let gathered = parties (inEuros (Just Provides) Nothing)
            gathered `shouldBe` nubOrd <$> gathered
            elem (party soleil) <$> gathered `shouldBe` Right False
        it "keeps the companies only when asked, and leaves the State out" $ do
            elem (party france) <$> parties (inEuros (Just Provides) Nothing) `shouldBe` Right True
            elem (party france) <$> parties (inEuros (Just Provides) (Just company)) `shouldBe` Right False
        it "totals euros only, one total per column that counts" $
            concatMap (.totals) . (.gathered) <$> sheet importer (day 6 30) soleil Nothing (inEuros (Just Provides) Nothing)
                `shouldSatisfy` either (const False) (\totals -> not (null totals) && all (\column -> null column || map fst column == [euro]) totals)
        it "totals nothing when it keeps both what is paid and what is received: the two do not add up" $
            concatMap (.totals) . (.gathered) <$> sheet importer (day 6 30) soleil Nothing (inEuros Nothing Nothing) `shouldSatisfy` either (const False) (all null)
        it "says so when what it keeps its rows by is not in the journal, instead of showing an empty table" $
            parties (inEuros (Just Provides) (Just (nth 9999))) `shouldBe` Left (KeptByNothing (nth 9999))
        it "names an agent the journal does not hold instead of showing an empty table" $
            (.headings) <$> sheet importer (day 6 30) euro Nothing (inEuros Nothing Nothing) `shouldBe` Left (Missing agents euro)
