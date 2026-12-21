{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

module TableSpec (spec) where

import Commitment.Commitment (Commitment (within))
import Configuration (Configuration (TableDisplay))
import Configuration.Table (Asked (..), Counted (..), FollowUpRows (..), FollowUpShown (..), MovementRows (..), MovementShown (..), PositionRows (..), PositionShown (..), Rows (..), ScheduleColumn (..), ScheduleRows (..), ScheduleShown (..), Side (..), Since (..), StatementRows (..), StatementShown (..), StockRows (..), StockShown (..), Table (..))
import Configuration.Table.FollowUpColumn qualified as Follow
import Configuration.Table.MovementColumn qualified as Passed
import Configuration.Table.PositionColumn qualified as Stood
import Configuration.Table.StatementColumn qualified as Stated
import Configuration.Table.StockColumn qualified as Stock
import Data.Containers.ListUtils (nubOrd)
import Data.Map.Strict qualified as Map
import Data.Maybe (isNothing)
import Data.UUID (UUID)
import Hierarchy.Type qualified as HType
import Importer
import Payload (Payload (AddedCommitment, Configured))
import Rea.Balance (Balance (..), Moved (..), Stocked (..), balances, movedBetween, unitOf)
import Rea.Balance qualified as Balance (countedIn)
import Rea.Calendar (monthOf)
import Rea.Due qualified as Due (Way (..))
import Rea.Problem (Problem (KeptByNothing, Missing, OpensNothing, ReadWithNothing, ReadWithTooMuch))
import Rea.State qualified as State (State (..))
import Rea.Statement qualified as Statement (Account (..), open, remaining, statement)
import Rea.Table (Cell (..), Gathered (..), Line (..), Opened (..), Sheet (..), readWithContract, sheet)
import Test.Hspec
import Type (Type (..))
import Typed.Type qualified as TType

-- | What falls due in euros, party by party, with what is left of it.
inEuros :: Maybe Side -> Maybe UUID -> Table
inEuros side partnerWithin =
    Table (nth 9100) "À payer" . FromSchedule $
        ScheduleRows side partnerWithin (Just euro) [ScheduleShown Partner "Fournisseur", ScheduleShown Remaining "Reste dû"] (Just Partner) Nothing

-- | The parties a table gathers its rows by, read for the importer.
parties :: Table -> Either Problem [Maybe Cell]
parties = fmap (map (.by) . (.gathered)) . sheet importer (day 6 30) soleil Nothing

party :: UUID -> Maybe Cell
party = Just . Names (TType TType.Agent)

-- | Where the deliveries the importer promised stand: what is promised and what is left to call.
promised :: Asked -> Table
promised contract =
    Table (nth 9101) "Volumes" . FromFollowUps $
        FollowUpRows contract (Just Provides) [FollowUpShown Follow.Partner "Client", FollowUpShown Follow.Promised "Promis", FollowUpShown Follow.LeftToCall "Reste à appeler"] Nothing Nothing False

-- | The rows of a table read for the importer, with the value its reader gives.
rowsOf :: Maybe UUID -> Table -> Either Problem [[Cell]]
rowsOf given = fmap (concatMap (map (.cells) . (.rows)) . (.gathered)) . sheet importer (day 6 30) soleil given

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
                read_ side = sheet s (day 6 30) glaces Nothing (Table (nth 9102) "Suivi" (FromFollowUps (FollowUpRows Every side [FollowUpShown Follow.Partner "Partie", FollowUpShown Follow.Promised "Promis"] Nothing Nothing False)))
                listed = elem [Blank, Counts 9000 alphonso] . concatMap (map (.cells) . (.rows)) . (.gathered)
                named = map (\(_, u, _) -> u) . (.unread)
            (\computed -> (listed computed, named computed)) <$> read_ Nothing `shouldBe` Right (True, [])
            (\computed -> (listed computed, named computed)) <$> read_ (Just Receives) `shouldBe` Right (False, [givreVolume])
        it "opens, from a line of what is due, the table that follows its contract" $ do
            let target = promised AtReading
                due = Table (nth 9103) "Dû" (FromSchedule (ScheduleRows Nothing Nothing Nothing [ScheduleShown Due "Échéance"] Nothing (Just target.uuid)))
                opened s = fmap (concatMap (map (.opens) . (.rows)) . (.gathered)) (sheet s (day 6 30) soleil Nothing due)
                withTarget = importerWith [Configured (TableDisplay target)]
            opened withTarget `shouldSatisfy` either (const False) (elem (Just (Opened target.uuid saleContract)))
            opened withTarget `shouldSatisfy` either (const False) (all (maybe True (\o -> o.table == target.uuid && Map.member o.with withTarget.contracts)))
        it "opens, from where a commitment stands, the table that follows its contract" $ do
            let target = promised AtReading
                every = Table (nth 9104) "Tout" (FromFollowUps (FollowUpRows Every Nothing [FollowUpShown Follow.Contract "Contrat"] Nothing (Just target.uuid) False))
                rows = concatMap (.rows) . (.gathered) <$> sheet (importerWith [Configured (TableDisplay target)]) (day 6 30) soleil Nothing every
            rows `shouldSatisfy` either (const False) (elem (Line [Names (TType TType.Contract) saleContract] (Just (Opened target.uuid saleContract)) True))
            rows `shouldSatisfy` either (const False) (all (\row -> (row.cells == [Blank]) == isNothing row.opens))
        it "opens nothing, and says why, when the table to open is gone or is read without a contract" $ do
            let due target = Table (nth 9103) "Dû" (FromSchedule (ScheduleRows Nothing Nothing Nothing [ScheduleShown Due "Échéance"] Nothing (Just target)))
                read_ s target = (\computed -> (all (all (isNothing . (.opens)) . (.rows)) computed.gathered, OpensNothing target `elem` computed.problems)) <$> sheet s (day 6 30) soleil Nothing (due target)
            read_ importer (nth 9101) `shouldBe` Right (True, True)
            read_ (importerWith [Configured (TableDisplay (promised Every))]) (nth 9101) `shouldBe` Right (True, True)
        it "shows the statement of an agent: one row per partner and resource type, kept by way and by what is open" $ do
            let stated openOnly = Table (nth 9105) "Soldes" (FromStatement (StatementRows (Just Provides) Nothing (Just euro) openOnly [StatementShown Stated.Partner "Fournisseur", StatementShown Stated.Remaining "Reste dû"] Nothing))
                expected keep = [[Names (TType TType.Agent) a.partner, Counts (Statement.remaining a) euro] | a <- snd (Statement.statement importer soleil), a.resourceType == euro, isProvided a.way, keep a]
                isProvided = \case Due.Provides -> True; Due.Receives -> False
            rowsOf Nothing (stated False) `shouldBe` Right (expected (const True))
            rowsOf Nothing (stated True) `shouldBe` Right (expected Statement.open)
            expected Statement.open `shouldSatisfy` \open -> not (null open) && length open < length (expected (const True))
            rowsOf (Just saleContract) (stated False) `shouldBe` Left ReadWithTooMuch
        it "shows what an agent owns and holds: one row per lot or resource type, kept by what it is counted in" $ do
            let stock within counted = Table (nth 9106) "Stock" (FromStock (StockRows within counted [StockShown Stock.Resource "Lot", StockShown Stock.ResourceType "Produit", StockShown Stock.Owns "À nous", StockShown Stock.Holds "Chez nous"] Nothing))
                followed = \case Lot resource _ -> Names (TType TType.Resource) resource; Kind _ -> Blank
                expected keep = [[followed what, Names (HType HType.ResourceType) (unitOf what), Counts b.rights (unitOf what), Counts b.control (unitOf what)] | ((who, what), b) <- Map.toList (snd (balances importer)), who == soleil, b.rights /= 0 || b.control /= 0, keep (unitOf what)]
            rowsOf Nothing (stock Nothing Nothing) `shouldBe` Right (expected (const True))
            rowsOf Nothing (stock (Just euro) Nothing) `shouldBe` Right (expected (== euro))
            expected (== euro) `shouldSatisfy` \money -> not (null money) && length money < length (expected (const True))
            rowsOf Nothing (stock (Just (nth 9199)) Nothing) `shouldBe` Left (KeptByNothing (nth 9199))
            rowsOf (Just saleContract) (stock Nothing Nothing) `shouldBe` Left ReadWithTooMuch
            -- counted in pallets of 900 kilos, a started one being a pallet: the lots stay, named by their own purée, and what no equivalence turns into pallets is left out and told
            let inPallets = stock Nothing (Just (Counted pallet True))
                pallets x = Counts (fromInteger (ceiling (x / 900 :: Rational))) pallet
                lots = [[followed what, Names (HType HType.ResourceType) (unitOf what), pallets b.rights, pallets b.control] | ((who, what@(Lot _ _)), b) <- Map.toList (snd (balances importer)), who == soleil, b.rights /= 0 || b.control /= 0]
                unturned = length (expected (const True)) - length lots
            rowsOf Nothing inPallets `shouldBe` Right lots
            (lots, unturned) `shouldSatisfy` \(some, others) -> not (null some) && others > 0
            length . (.unread) <$> sheet importer (day 6 30) soleil Nothing inPallets `shouldBe` Right unturned
            rowsOf Nothing (stock Nothing (Just (Counted (nth 9199) False))) `shouldBe` Left (Missing (HType HType.ResourceType) (nth 9199))
            -- what the journal shows below zero is a started pallet too, not none
            Balance.countedIn importer (day 6 30) (Counted pallet True) (Kind alphonso) (Balance (-500) 500) `shouldBe` Right (Balance (-1) 1)
        it "shows where an agent stands towards a State: one row per month, with what it owes, what it is owed and the balance" $ do
            let vat towards = Table (nth 9107) "TVA" (FromPosition (PositionRows towards [PositionShown Stood.Month "Mois", PositionShown Stood.ResourceType "Monnaie", PositionShown Stood.Owes "Collectée", PositionShown Stood.IsOwed "Déductible", PositionShown Stood.Balance "Solde"] Nothing))
                month m = InMonth (monthOf (day m 1))
                money = Names (HType HType.ResourceType) euro
            rowsOf Nothing (vat france)
                `shouldBe` Right
                    [ [month 5, money, Counts 910.80 euro, Counts 0 euro, Counts (-910.80) euro]
                    , [month 6, money, Counts 181.50 euro, Counts 249.90 euro, Counts 68.40 euro]
                    ]
            -- a total adds up the months, and a month adds up with nothing
            map (.totals) . (.gathered) <$> sheet importer (day 6 30) soleil Nothing (vat france)
                `shouldBe` Right [[[], [], [(euro, 1092.30)], [(euro, 249.90)], [(euro, -842.40)]]]
            -- an agent the journal does not hold is told, not shown as owed nothing
            (\computed -> (computed.gathered, computed.problems)) <$> sheet importer (day 6 30) soleil Nothing (vat (nth 9199))
                `shouldBe` Right ([], [Missing (TType TType.Agent) (nth 9199)])
            rowsOf (Just saleContract) (vat france) `shouldBe` Left ReadWithTooMuch
        it "shows what an agent received and handed over since the start of the month or of the year the table is read in" $ do
            let passed since within = Table (nth 9108) "Mouvements" (FromMovements (MovementRows since within [MovementShown Passed.ResourceType "Quoi", MovementShown Passed.Received "Reçu", MovementShown Passed.Provided "Remis"]))
                expected from keep = [[Names (HType HType.ResourceType) unit, Counts m.received unit, Counts m.provided unit] | ((who, unit), m) <- Map.toList (snd (movedBetween importer from (day 6 30))), who == soleil, keep unit]
            rowsOf Nothing (passed StartOfYear Nothing) `shouldBe` Right (expected (day 1 1) (const True))
            rowsOf Nothing (passed StartOfMonth Nothing) `shouldBe` Right (expected (day 6 1) (const True))
            rowsOf Nothing (passed StartOfYear (Just alphonso)) `shouldBe` Right (expected (day 1 1) (== alphonso))
            -- the year holds more than its last month, and the purée is one row of several
            (expected (day 6 1) (const True), expected (day 1 1) (== alphonso)) `shouldSatisfy` \(june, purée) -> not (null june) && june /= expected (day 1 1) (const True) && length purée == 1
            -- each row is a resource type: nothing is totalled
            map (.totals) . (.gathered) <$> sheet importer (day 6 30) soleil Nothing (passed StartOfYear (Just alphonso)) `shouldBe` Right [[[], [], []]]
            rowsOf Nothing (passed StartOfYear (Just (nth 9199))) `shouldBe` Left (KeptByNothing (nth 9199))
            rowsOf (Just saleContract) (passed StartOfYear Nothing) `shouldBe` Left ReadWithTooMuch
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
