{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The case of the fruit importer (@docs/cases/fruit-importer.md@), entered
through the operations as a client would, from an empty journal: the views
then give the figures of the case.
-}
module ImporterSpec (spec) where

import Control.Monad (void)
import Data.Aeson (Value (..), object, parseJSON, toJSON, (.=))
import Data.Aeson.Types (Pair, parseMaybe)
import Data.Foldable (for_, toList, traverse_)
import Data.List (sort)
import Data.Map.Strict qualified as Map
import Data.Scientific (Scientific)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Calendar (fromGregorian)
import Data.Traversable (for)
import Data.UUID (UUID)
import Desk
import Rea.Calendar (startOf)
import Test.Hspec

-- | What the story leaves to ask the views about.
data Told = Told
    { soleil :: UUID
    , quai :: UUID
    , france :: UUID
    , switzerland :: UUID
    , euro :: UUID
    , pallet :: UUID
    , currencies :: UUID
    -- ^ The group of the three currencies.
    , purées :: UUID
    , coldRoom :: UUID
    {- ^ The group of lots that holds the lot A-01 alone.
    ^ The group of the three purées.
    -}
    , givreVolume :: UUID
    , calls :: [UUID]
    -- ^ The calls of Givre et Fils on its volume, oldest first.
    , storageInvoice :: UUID
    -- ^ The group that holds the lines of the storage invoice of May.
    , d1 :: UUID
    , d2 :: UUID
    , terms :: UUID
    , ordered :: UUID
    , payment :: UUID
    , beyondCall :: [Pair]
    -- ^ One more kilo delivered to Givre et Fils for its first call, which is delivered in full.
    , otherPurée :: [Pair]
    -- ^ One kilo of kesar purée delivered for the volume Givre et Fils agreed on, which is of alphonso purée and has room left.
    , credited :: IO ()
    -- ^ On 18 June the keeper takes 36.00 € off the storage of the lot A-01: a credit note, entered when asked.
    , lowered :: IO ()
    -- ^ On 22 June the grower takes 540.00 € off the price of the lot A-01, and no goods come back: entered when asked.
    }

{- | A State that collects a tax under its law, and the currency it is owed
in when that is not the one of the price.
-}
data Collector = Collector
    { state :: UUID
    , law :: UUID
    , owedIn :: Maybe UUID
    }

-- | The case, entered in the order it is told.
story :: Desk -> IO Told
story d = do
    -- who
    company <- new d "add_type" ["kind" =: "agent_type", "name" =: "Company"]
    stateType <- new d "add_type" ["kind" =: "agent_type", "name" =: "State"]
    [soleil, ratna, verger, givre, ocean, quai, glaces, jura] <-
        for ["Soleil Import", "Ratna Orchards", "Verger du Piémont", "Givre et Fils", "Océan Transit", "Entrepôts du Quai", "Glaces du Léman", "Transports du Jura"] $ \name ->
            new d "add_item" ["kind" =: "agent", "name" =: name, "type" .= company]
    [france, switzerland] <-
        for ["French State", "Swiss State"] $ \name ->
            new d "add_item" ["kind" =: "agent", "name" =: name, "type" .= stateType]
    -- what is counted
    [euro, dollar, franc, alphonso, kesar, apricot, pallet, seaFreight, roadFreight, storage, insurance, kilo] <-
        for ["Euro", "US dollar", "Swiss franc", "Alphonso mango purée", "Kesar mango purée", "Apricot purée", "Pallet", "Sea freight", "Road freight", "Storage", "Insurance", "Kilo"] $ \name ->
            new d "add_type" ["kind" =: "resource_type", "name" =: name]
    family <- new d "add_group_type" ["name" =: "Family", "one_per_item" .= False]
    [currencies, purées] <-
        for [("Currencies", [euro, dollar, franc]), ("Purées", [alphonso, kesar, apricot])] $ \(name, members) -> do
            group <- new d "add_group" ["name" =: name, "type" .= family, "holds" =: "resource_type"]
            group <$ for_ members (\member -> write d "put_in_group" ["item" .= member, "group" .= group])
    lotA <- new d "add_resource" ["name" =: "A-01", "type" .= alphonso, "quantity" .= n 18000]
    coldRoom <- new d "add_group" ["name" =: "Cold room 1", "type" .= family, "holds" =: "resource"]
    void $ write d "put_in_group" ["item" .= lotA, "group" .= coldRoom]
    lotK <- new d "add_resource" ["name" =: "K-01", "type" .= kesar, "quantity" .= n 2000]
    for_ [(dollar, euro, 0.92, "2026-03-02"), (dollar, euro, 0.90, "2026-03-20"), (dollar, euro, 0.91, "2026-05-04"), (euro, franc, 0.95, "2026-06-01"), (pallet, alphonso, 900, "2026-01-01"), (pallet, kesar, 900, "2026-01-01"), (alphonso, kilo, 1, "2026-01-01"), (kesar, kilo, 1, "2026-01-01")] $ \(from, to, factor, since) ->
        write d "define_equivalence" ["from" .= from, "to" .= to, "factor" .= n factor, "since" =: since]
    -- what can happen and be promised
    rights <- new d "add_event_type" ["name" =: "Hand-over of rights", "hands_over" =: "rights"]
    goods <- new d "add_event_type" ["name" =: "Hand-over of goods", "hands_over" =: "control"]
    [boughtAbroad, foodSold, service, boughtInUnion, freightCarried, payment, swissFood, swissService] <-
        for ["Goods bought abroad", "Food sold in France", "Service in France", "Goods bought in the Union", "Freight carried", "Payment", "Food delivered in Switzerland", "Service in Switzerland"] $ \name ->
            new d "add_event_type" ["name" =: name, "parent" .= rights, "hands_over" =: "rights"]
    [goodsOrder, moneyOwed, volume, call, serviceOrder, taxOwed] <-
        for ["Order of goods", "Money owed", "Volume", "Call", "Order of a service", "Tax owed"] $ \name ->
            new d "add_commitment_type" ["name" =: name]
    -- the terms
    let cents = ["round_to" .= n 0.01]
    purchaseTerms <- new d "add_contract_type" ["name" =: "30 % on order, 70 % 45 days after shipment", "reach" =: "own_contracts"]
    void $ write d "add_payment_term" (["contract_type" .= purchaseTerms, "on" .= fires "committed" goodsOrder, "ratio" .= n 0.3, "base" =: "before_additions", "due" .= ([] :: [Value])] <> cents)
    void $ write d "add_payment_term" (["contract_type" .= purchaseTerms, "on" .= fires "fulfilled" boughtAbroad, "ratio" .= n 0.7, "base" =: "before_additions", "due" .= [addDays 45]] <> cents)
    saleTerms <- new d "add_contract_type" ["name" =: "30 days after delivery, then the 15th", "reach" =: "own_contracts"]
    void $ write d "add_payment_term" (["contract_type" .= saleTerms, "on" .= fires "fulfilled" foodSold, "ratio" .= n 1, "base" =: "with_additions", "due" .= [addDays 30, nextDayOfMonth 15]] <> cents)
    -- fired by the service, as its tax is: the term then gives its date to the price and to the tax
    invoiceTerms <- new d "add_contract_type" ["name" =: "30 days from the invoice", "reach" =: "own_contracts"]
    void $ write d "add_payment_term" (["contract_type" .= invoiceTerms, "on" .= fires "fulfilled" service, "ratio" .= n 1, "base" =: "with_additions", "due" .= [addDays 30]] <> cents)
    plainTerms <- new d "add_contract_type" ["name" =: "No particular terms", "reach" =: "own_contracts"]
    french <- (\law -> Collector france law Nothing) <$> new d "add_contract_type" ["name" =: "French tax law", "reach" =: "every_exchange"]
    swiss <- (\law -> Collector switzerland law (Just franc)) <$> new d "add_contract_type" ["name" =: "Swiss tax law", "reach" =: "every_exchange"]
    let tax :: Collector -> UUID -> Scientific -> Value -> Value -> IO ()
        tax to kind rate provider receiver =
            void . write d "add_created_commitment" $
                ["contract_type" .= to.law, "on" .= fires "fulfilled" kind, "type" .= taxOwed, "provider" .= provider, "receiver" .= receiver, "ratio" .= n rate, "base" =: "before_additions", "due" .= [endOfMonth, addDays 20]]
                    <> ["expressed_in" .= currency | currency <- toList to.owedIn]
                    <> cents
        -- a tax invoiced with what is sold: added to the price, owed by the seller to the State and by the State to the buyer
        invoiced :: Collector -> (UUID, Scientific) -> IO ()
        invoiced to (kind, rate) =
            void . write d "add_tax" $
                ["contract_type" .= to.law, "on" .= fires "fulfilled" kind, "state" .= to.state, "type" .= taxOwed, "rate" .= n rate, "due" .= [endOfMonth, addDays 20]]
                    <> ["expressed_in" .= currency | currency <- toList to.owedIn]
                    <> cents
    for_ [(foodSold, 0.055), (service, 0.2)] (invoiced french)
    tax french boughtInUnion 0.055 (the "receiver") (named france)
    tax french boughtInUnion 0.055 (named france) (the "receiver")
    for_ [(swissFood, 0.026), (swissService, 0.081)] (invoiced swiss)
    -- the contracts and the deals
    purchaseContract <- new d "add_item" ["kind" =: "contract", "name" =: "Purchase from Ratna Orchards", "type" .= purchaseTerms]
    saleContract <- new d "add_item" ["kind" =: "contract", "name" =: "Season of Givre et Fils", "type" .= saleTerms]
    [freightContract, apricotContract, glacesContract, carriageContract] <-
        for ["Freight of the container", "Purchase from Verger du Piémont", "Sale to Glaces du Léman", "Carriage by Transports du Jura"] $ \name ->
            new d "add_item" ["kind" =: "contract", "name" =: name, "type" .= plainTerms]
    storageContract <- new d "add_item" ["kind" =: "contract", "name" =: "Storage of May", "type" .= invoiceTerms]
    deal <- new d "add_type" ["kind" =: "process_type", "name" =: "Deal"]
    d1 <- new d "add_item" ["kind" =: "process", "name" =: "D1", "type" .= deal]
    d2 <- new d "add_item" ["kind" =: "process", "name" =: "D2", "type" .= deal]
    let exchange :: UUID -> Text -> Value -> Value -> IO (UUID, UUID)
        exchange contract agreed given back =
            news d "agree_exchange" ["contract" .= contract, "agreed" =: agreed, "given" .= given, "in_return" .= back] >>= \case
                [one, other] -> pure (one, other)
                _ -> fail "an exchange is two commitments"
        event :: UUID -> (UUID, UUID) -> UUID -> Scientific -> Text -> [(UUID, Scientific)] -> Maybe UUID -> IO UUID
        event kind parties resource quantity on fulfils process =
            new d "record_event" $
                ["type" .= kind, "provider" .= fst parties, "receiver" .= snd parties, "resource" .= resource, "quantity" .= n quantity, "on" =: on]
                    <> ["fulfils" .= [object ["commitment" .= c, "quantity" .= n q] | (c, q) <- fulfils]]
                    <> ["process" .= p | p <- toList process]
        move :: (UUID, UUID) -> UUID -> Scientific -> Text -> IO ()
        move parties resource quantity on = void (event goods parties resource quantity on [] Nothing)
    -- the purchase
    (orderA, owedA) <- exchange purchaseContract "2026-03-02" (promise goodsOrder (ratna, soleil) alphonso 18000 "2026-03-20") (promise moneyOwed (soleil, ratna) dollar 21600 "2026-05-04")
    (orderK, owedK) <- exchange purchaseContract "2026-03-02" (promise goodsOrder (ratna, soleil) kesar 2000 "2026-03-20") (promise moneyOwed (soleil, ratna) dollar 3000 "2026-05-04")
    void $ event payment (soleil, ratna) dollar 7380 "2026-03-03" [(owedA, 6480), (owedK, 900)] Nothing
    void $ event boughtAbroad (ratna, soleil) lotA 18000 "2026-03-20" [(orderA, 18000)] (Just d1)
    void $ event boughtAbroad (ratna, soleil) lotK 2000 "2026-03-20" [(orderK, 2000)] (Just d2)
    move (ratna, ocean) lotA 18000 "2026-03-20"
    move (ratna, ocean) lotK 2000 "2026-03-20"
    void $ event payment (soleil, ratna) dollar 17220 "2026-05-04" [(owedA, 15120), (owedK, 2100)] Nothing
    -- the freight
    (freightOrder, freightOwed) <- exchange freightContract "2026-03-20" (promise serviceOrder (ocean, soleil) seaFreight 1 "2026-03-25") (promise moneyOwed (soleil, ocean) euro 2000 "2026-04-24")
    freightDone <- event freightCarried (ocean, soleil) seaFreight 1 "2026-03-25" [(freightOrder, 1)] Nothing
    -- among lots the carrier has none of, there is nothing to split by: nothing is written
    refused d "allocate_cost" ["event" .= freightDone, "held_by" .= ocean, "counted_in" .= kilo, "round_up" .= False, "on" =: "2026-03-25", "lots_within" .= euro] `shouldReturn` Just "unprocessable"
    void $ write d "allocate_cost" ["event" .= freightDone, "held_by" .= ocean, "counted_in" .= kilo, "round_up" .= False, "on" =: "2026-03-25", "lots_within" .= purées]
    void $ event payment (soleil, ocean) euro 2000 "2026-04-24" [(freightOwed, 2000)] Nothing
    move (ocean, quai) lotA 18000 "2026-04-30"
    move (ocean, quai) lotK 2000 "2026-04-30"
    -- the sale
    (givreVolume, givreOwes) <- exchange saleContract "2026-04-15" (promise volume (soleil, givre) alphonso 9000 "2026-09-30") (promise moneyOwed (givre, soleil) euro 20700 "2026-09-30")
    calls <- for [(4500, "2026-04-28", "2026-05-06"), (2700, "2026-05-12", "2026-05-20")] $ \(quantity, agreed, due) -> do
        called <- new d "add_call" ["within" .= givreVolume, "type" .= call, "quantity" .= n quantity, "agreed" =: agreed, "due" =: due]
        void $ event foodSold (soleil, givre) lotA quantity due [(called, quantity)] (Just d1)
        called <$ move (quai, givre) lotA quantity due
    let beyondCall = ["type" .= foodSold, "provider" .= soleil, "receiver" .= givre, "resource" .= lotA, "quantity" .= n 1, "on" =: "2026-05-21", "fulfils" .= [object ["commitment" .= c, "quantity" .= n 1] | c <- take 1 calls]]
    let otherPurée = ["type" .= foodSold, "provider" .= soleil, "receiver" .= givre, "resource" .= lotK, "quantity" .= n 1, "on" =: "2026-05-21", "fulfils" .= [object ["commitment" .= givreVolume, "quantity" .= n 1]]]
    void $ event payment (givre, soleil) euro 10919.25 "2026-06-12" [(givreOwes, 10919.25)] Nothing
    -- the storage invoice: a group that holds the two commitments of each of its lines
    invoice <- new d "add_group_type" ["name" =: "Invoice", "one_per_item" .= False]
    storageInvoice <- new d "add_group" ["name" =: "Storage invoice of May", "type" .= invoice, "holds" =: "commitment"]
    let onInvoice :: [UUID] -> IO ()
        onInvoice = traverse_ (\line -> write d "put_in_group" ["item" .= line, "group" .= storageInvoice])
    let monday day = ["on" =: day]
    -- the term gives 1 July, 30 days after the invoice; the date entered with the money says the same
    for_ [(storage, 23, 92, monday "2026-05-04"), (storage, 18, 72, monday "2026-05-11"), (storage, 18, 72, monday "2026-05-18"), (storage, 15, 60, monday "2026-05-25"), (insurance, 23, 46, ["on" =: "2026-05-01", "peak_until" =: "2026-05-31"])] $ \(kind, pallets, amount, counted) -> do
        (ordered, owed) <- exchange storageContract "2026-06-01" (promise serviceOrder (quai, soleil) kind pallets "2026-06-01") (promise moneyOwed (soleil, quai) euro amount "2026-07-01")
        onInvoice [ordered, owed]
        done <- event service (quai, soleil) kind pallets "2026-06-01" [(ordered, pallets)] Nothing
        void $ write d "allocate_cost" (["event" .= done, "held_by" .= quai, "counted_in" .= pallet, "round_up" .= True] <> counted)
    -- the purchase in another country of the Union
    (apricotOrder, _) <- exchange apricotContract "2026-06-03" (promise goodsOrder (verger, soleil) apricot 3000 "2026-06-03") (promise moneyOwed (soleil, verger) euro 3300 "2026-07-03")
    void $ event boughtInUnion (verger, soleil) apricot 3000 "2026-06-03" [(apricotOrder, 3000)] Nothing
    -- the sale delivered in another country, and its carriage invoiced in francs
    (glacesOrder, _) <- exchange glacesContract "2026-06-10" (promise goodsOrder (soleil, glaces) apricot 1000 "2026-06-10") (promise moneyOwed (glaces, soleil) euro 2000 "2026-07-10")
    void $ event swissFood (soleil, glaces) apricot 1000 "2026-06-10" [(glacesOrder, 1000)] Nothing
    (carriageOrder, _) <- exchange carriageContract "2026-06-10" (promise serviceOrder (jura, soleil) roadFreight 1 "2026-06-10") (promise moneyOwed (soleil, jura) franc 300 "2026-07-10")
    void $ event swissService (jura, soleil) roadFreight 1 "2026-06-10" [(carriageOrder, 1)] Nothing
    let credited = do
            serviceCredited <- new d "add_event_type" ["name" =: "Service credited in France", "parent" .= service, "hands_over" =: "rights_back"]
            -- a contract of its own, with no terms: under the terms of the invoice, a child of the service type
            -- would fire them too, and the credit would fall due 30 days after its own day
            creditContract <- new d "add_item" ["kind" =: "contract", "name" =: "Credit on the storage of May", "type" .= plainTerms]
            (back, refund) <- exchange creditContract "2026-06-18" (promise serviceOrder (soleil, quai) storage 1 "2026-06-18") (promise moneyOwed (quai, soleil) euro 36 "2026-07-01")
            void $ event serviceCredited (soleil, quai) storage 1 "2026-06-18" [(back, 1)] (Just d1)
            onInvoice [back, refund]
        lowered = do
            -- a resource type made for the reduction: the purée named would show one kilo less in the stock of the importer
            reduction <- new d "add_type" ["kind" =: "resource_type", "name" =: "Price reduction"]
            purchaseCredited <- new d "add_event_type" ["name" =: "Goods bought abroad, credited", "parent" .= boughtAbroad, "hands_over" =: "rights_back"]
            loweredContract <- new d "add_item" ["kind" =: "contract", "name" =: "Price lowered on the lot A-01", "type" .= plainTerms]
            (back, _) <- exchange loweredContract "2026-06-22" (promise goodsOrder (soleil, ratna) reduction 1 "2026-06-22") (promise moneyOwed (ratna, soleil) euro 540 "2026-07-22")
            void $ event purchaseCredited (soleil, ratna) reduction 1 "2026-06-22" [(back, 1)] (Just d1)
    pure Told{lowered, soleil, quai, france, switzerland, euro, pallet, currencies, purées, coldRoom, givreVolume, calls, storageInvoice, d1, d2, terms = purchaseTerms, ordered = goodsOrder, payment, beyondCall, otherPurée, credited}

{- | A line of a schedule as the case writes it: the day, the currency, the
way and the amount. The lines of one day come in the order of the identifiers
of their currencies, which the desk draws at random: they are sorted here.
-}
cash :: Value -> [(Value, Value, Value, Value)]
cash answer =
    sort
        [ (at ["due"] line, currency, at ["way"] line, at ["amount"] line)
        | line <- rowsAt ["lines"] answer
        , let currency = at ["resource_type", "name"] line
        , currency `elem` ["Euro", "US dollar", "Swiss franc"]
        ]

-- | The totals of the schedule of a group in euros: what each agent owes each other, all due dates together.
owedOn :: UUID -> Desk -> IO [(Value, Value, Value)]
owedOn group d = map (\(provider, receiver, amount, _) -> (provider, receiver, amount)) <$> netOn group d

-- | The same totals, each with what is left of it once what the receiver owes the provider is taken off.
netOn :: UUID -> Desk -> IO [(Value, Value, Value, Value)]
netOn group d = do
    totals <- rowsAt ["totals"] <$> ask d "schedule" ["group" .= group]
    pure (sort [(at ["provider", "name"] total, at ["receiver", "name"] total, at ["amount"] total, at ["net"] total) | total <- totals, at ["resource_type", "name"] total == "Euro"])

spec :: Spec
spec = beforeAll (desk >>= \d -> (,) d <$> story d) . describe "the fruit importer, entered through the operations" $ do
    it "names what it added" $ \(d, _) -> do
        listed <- ask d "list_items" ["kind" =: "agent"]
        map (at ["name"]) (rowsAt ["items"] listed) `shouldContain` ["Soleil Import"]

    it "gives what falls due per day and per currency" $ \(d, told) -> do
        answer <- ask d "agent_schedule" ["agent" .= told.soleil]
        at ["problems"] answer `shouldBe` toJSON ([] :: [Text])
        cash answer
            `shouldBe` [ ("2026-03-02", "US dollar", "provides", n 7380)
                       , ("2026-04-24", "Euro", "provides", n 2000)
                       , ("2026-05-04", "US dollar", "provides", n 17220)
                       , ("2026-06-15", "Euro", "receives", n 10919.25)
                       , ("2026-06-20", "Euro", "provides", n 910.80)
                       , ("2026-07-01", "Euro", "provides", n 410.40)
                       , ("2026-07-03", "Euro", "provides", n 3300)
                       , ("2026-07-10", "Euro", "receives", n 2052)
                       , ("2026-07-10", "Swiss franc", "provides", n 324.30)
                       , ("2026-07-15", "Euro", "receives", n 6551.55)
                       , ("2026-07-20", "Euro", "provides", n 181.50)
                       , ("2026-07-20", "Euro", "receives", n 249.90)
                       , ("2026-07-20", "Swiss franc", "provides", n 49.40)
                       , ("2026-07-20", "Swiss franc", "receives", n 24.30)
                       , ("2026-09-30", "Euro", "receives", n 4140)
                       ]

    it "leaves on 16 June every line from 20 June on still to come" $ \(d, told) -> do
        answer <- ask d "agent_schedule" ["agent" .= told.soleil, "as_of" =: "2026-06-16"]
        take 1 [at ["due"] line | line <- rowsAt ["lines"] answer, at ["left"] line /= n 0, at ["resource_type", "name"] line == "Euro"] `shouldBe` ["2026-06-20"]

    it "follows the volume of the customer: four fifths called, 1,800 kg left to call" $ \(d, told) -> do
        answer <- ask d "follow_up" ["commitment" .= told.givreVolume]
        (at ["promised"] answer, at ["called"] answer, at ["fulfilled"] answer, at ["left_to_call"] answer, at ["called_share"] answer) `shouldBe` (n 9000, n 7200, n 7200, n 1800, n 0.8)

    it "follows every promise of the importer at once: the volume of that customer is there, the calls made within it are not" $ \(d, told) -> do
        answer <- ask d "follow_ups" ["agent" .= told.soleil]
        let goods = [row | row <- rowsAt ["rows"] answer, at ["receiver", "name"] row == "Givre et Fils", at ["resource_type", "name"] row == "Alphonso mango purée"]
        [(at ["commitment"] row, at ["follow_up", "promised"] row, at ["follow_up", "left_to_call"] row) | row <- goods] `shouldBe` [(toJSON told.givreVolume, n 9000, n 1800)]
        rowsAt ["problems"] answer `shouldBe` []
        refused d "follow_ups" ["contract" .= told.soleil] `shouldReturn` Just "not found"

    it "tells what the importer owns on 31 May, and that it holds none of it" $ \(d, told) -> do
        answer <- ask d "stock" ["agent" .= told.soleil, "as_of" =: "2026-05-31"]
        [(at ["resource", "name"] row, at ["owns"] row, at ["holds"] row) | row <- rowsAt ["rows"] answer, at ["resource"] row /= Null]
            `shouldMatchList` [("A-01", n 10800, n 0), ("K-01", n 2000, n 0)]

    it "counts in pallets what the warehouse keeper holds, a started pallet being a pallet" $ \(d, told) -> do
        answer <- ask d "stock" ["agent" .= told.quai, "as_of" =: "2026-05-31", "counted_in" .= told.pallet, "round_up" .= True]
        [(at ["resource", "name"] row, at ["holds"] row) | row <- rowsAt ["rows"] answer, at ["resource"] row /= Null]
            `shouldMatchList` [("A-01", n 12), ("K-01", n 3)]

    it "shows the importer its stock and its money in its own words: two tables of the same view" $ \(d, told) -> do
        let stockOf name within = ["name" =: (name :: Text), "stock" .= object ["resource_type_within" .= (within :: UUID), "columns" .= [headed "resource" "Lot", headed "resource_type" "Produit", headed "owns" "À nous", headed "holds" "Chez nous"]]]
            lines_ answer = [(at ["item", "name"] lot, at ["item", "name"] kind, at ["amount"] owns, at ["amount"] holds) | group <- rowsAt ["groups"] answer, [lot, kind, owns, holds] <- map (rowsAt ["cells"]) (rowsAt ["rows"] group)]
        void (news d "add_table" (stockOf "Stock" told.purées))
        void (news d "add_table" (stockOf "Trésorerie" told.currencies))
        goods <- tableNamed d "Stock"
        money <- tableNamed d "Trésorerie"
        stocked <- ask d "read_table" ["table" .= goods, "agent" .= told.soleil, "as_of" =: "2026-05-31"]
        lines_ stocked `shouldMatchList` [("A-01", "Alphonso mango purée", n 10800, n 0), ("K-01", "Kesar mango purée", n 2000, n 0)]
        [map (sort . map (at ["amount"]) . rowsAt []) (rowsAt ["totals"] group) | group <- rowsAt ["groups"] stocked] `shouldBe` [[[], [], [n 2000, n 10800], [n 0, n 0]]]
        [at ["opens"] row | group <- rowsAt ["groups"] stocked, row <- rowsAt ["rows"] group] `shouldSatisfy` all (== Null)
        kept <- ask d "read_table" ["table" .= goods, "agent" .= told.quai, "as_of" =: "2026-05-31"]
        lines_ kept `shouldMatchList` [("A-01", "Alphonso mango purée", n 0, n 10800), ("K-01", "Kesar mango purée", n 0, n 2000)]
        void (news d "add_table" (stockOf "Chambre 1" told.coldRoom))
        room <- tableNamed d "Chambre 1"
        chilled <- ask d "read_table" ["table" .= room, "agent" .= told.soleil, "as_of" =: "2026-05-31"]
        lines_ chilled `shouldBe` [("A-01", "Alphonso mango purée", n 10800, n 0)]
        -- the same goods counted in pallets, a started pallet being a pallet: what the stock operation gives for the keeper
        void . news d "add_table" $
            ["name" =: "Palettes", "stock" .= object ["counted_in" .= told.pallet, "round_up" .= True, "columns" .= [headed "resource" "Lot", headed "resource_type" "Produit", headed "owns" "À nous", headed "holds" "Chez nous"]]]
        pallets <- tableNamed d "Palettes"
        racked <- ask d "read_table" ["table" .= pallets, "agent" .= told.quai, "as_of" =: "2026-05-31"]
        lines_ racked `shouldMatchList` [("A-01", "Alphonso mango purée", n 0, n 12), ("K-01", "Kesar mango purée", n 0, n 3)]
        [map (map (\total -> (at ["amount"] total, at ["unit", "name"] total)) . rowsAt []) (rowsAt ["totals"] group) | group <- rowsAt ["groups"] racked] `shouldBe` [[[], [], [(n 0, "Pallet")], [(n 15, "Pallet")]]]
        -- the table keeps every resource type: what the importer owns that is no lot (its money, a service it received) does not turn into pallets: it is left out and told
        unturned <- ask d "read_table" ["table" .= pallets, "agent" .= told.soleil, "as_of" =: "2026-05-31"]
        lines_ unturned `shouldMatchList` [("A-01", "Alphonso mango purée", n 12, n 0), ("K-01", "Kesar mango purée", n 3, n 0)]
        uncounted <- ask d "stock" ["agent" .= told.soleil, "as_of" =: "2026-05-31"]
        let others = [at ["resource_type", "name"] row | row <- rowsAt ["rows"] uncounted, at ["resource"] row == Null]
        others `shouldContain` ["Euro"]
        length (rowsAt ["problems"] unturned) `shouldBe` length others
        [said | String said <- rowsAt ["problems"] unturned, "Euro: " `T.isPrefixOf` said] `shouldSatisfy` ((== 1) . length)
        refused d "stock" ["agent" .= told.quai, "round_up" .= True] `shouldReturn` Just "invalid input"
        refused d "add_table" ["name" =: "Rien", "stock" .= object ["round_up" .= True, "columns" .= [headed "owns" "À nous"]]] `shouldReturn` Just "invalid input"
        refused d "add_table" ["name" =: "Rien", "stock" .= object ["counted_in" .= told.soleil, "columns" .= [headed "owns" "À nous"]]] `shouldReturn` Just "not found"
        paid <- ask d "read_table" ["table" .= money, "agent" .= told.soleil, "as_of" =: "2026-05-31"]
        -- the journal holds no money the importer had before its first payment: what it paid shows below zero
        lines_ paid `shouldMatchList` [(Null, "Euro", n (-2000), n 0), (Null, "US dollar", n (-24600), n 0)]
        refused d "read_table" ["table" .= goods, "agent" .= told.soleil, "with" .= told.euro] `shouldReturn` Just "invalid input"
        refused d "add_table" ["name" =: "Rien", "stock" .= object ["resource_type_within" .= told.soleil, "columns" .= [headed "owns" "À nous"]]] `shouldReturn` Just "invalid input"
        refused d "add_table" ["name" =: "Rien", "stock" .= object ["columns" .= ([] :: [Value])]] `shouldReturn` Just "invalid input"
        traverse_ (\table -> news d "remove_table" ["table" .= table]) [goods, money, room, pallets]

    it "gives the position towards the French State, month by month" $ \(d, told) -> do
        answer <- ask d "position" ["agent" .= told.soleil, "towards" .= told.france]
        [(at ["month"] row, at ["owes"] row, at ["is_owed"] row, at ["balance"] row) | row <- rowsAt ["rows"] answer]
            `shouldBe` [("2026-05", n 910.80, n 0, n (-910.80)), ("2026-06", n 181.50, n 249.90, n 68.40)]

    it "shows the importer its tax in its own words: a table of its position towards the French State" $ \(d, told) -> do
        void . news d "add_table" $
            ["name" =: "TVA", "position" .= object ["towards" .= told.france, "columns" .= [headed "month" "Mois", headed "owes" "Collectée", headed "is_owed" "Déductible", headed "balance" "Solde"]]]
        vat <- tableNamed d "TVA"
        let months answer = [(at ["month"] month, at ["amount"] owes, at ["amount"] isOwed, at ["amount"] balance) | group <- rowsAt ["groups"] answer, row <- rowsAt ["rows"] group, [month, owes, isOwed, balance] <- [rowsAt ["cells"] row]]
        whole <- ask d "read_table" ["table" .= vat, "agent" .= told.soleil, "as_of" =: "2026-06-30"]
        at ["headings"] whole `shouldBe` toJSON (["Mois", "Collectée", "Déductible", "Solde"] :: [Text])
        months whole `shouldBe` [("2026-05", n 910.80, n 0, n (-910.80)), ("2026-06", n 181.50, n 249.90, n 68.40)]
        -- read as of the end of May, June has not happened
        may <- ask d "read_table" ["table" .= vat, "agent" .= told.soleil, "as_of" =: "2026-05-31"]
        months may `shouldBe` [("2026-05", n 910.80, n 0, n (-910.80))]
        refused d "add_table" ["name" =: "Rien", "position" .= object ["towards" .= told.euro, "columns" .= [headed "balance" "Solde"]]] `shouldReturn` Just "not found"
        refused d "add_table" ["name" =: "Rien", "position" .= object ["towards" .= told.france, "columns" .= ([] :: [Value])]] `shouldReturn` Just "invalid input"
        void (news d "remove_table" ["table" .= vat])

    it "gives the position towards the Swiss State in francs, at the rate of the day of the delivery" $ \(d, told) -> do
        answer <- ask d "position" ["agent" .= told.soleil, "towards" .= told.switzerland]
        at ["problems"] answer `shouldBe` toJSON ([] :: [Text])
        [(at ["month"] row, at ["resource_type", "name"] row, at ["owes"] row, at ["is_owed"] row, at ["balance"] row) | row <- rowsAt ["rows"] answer]
            `shouldBe` [("2026-06", "Swiss franc", n 49.40, n 24.30, n (-25.10))]

    it "sums up the first deal: its cost, what was sold and the margin" $ \(d, told) -> do
        answer <- ask d "process_summary" ["process" .= told.d1, "agent" .= told.soleil, "valued_in" .= told.euro]
        (at ["cost"] answer, at ["revenue"] answer) `shouldBe` (n 21528, n 16560)
        map (\field -> at ["margin", field] answer) ["bought", "unit_cost", "sold_quantity", "cost_of_sold", "margin"] `shouldBe` [n 18000, n 1.196, n 7200, n 8611.20, n 7948.80]

    it "lists every deal with its cost and its margin for the importer, and with what its storage brought in for the keeper" $ \(d, told) -> do
        answer <- ask d "process_summaries" ["agent" .= told.soleil, "valued_in" .= told.euro]
        [(at ["cost"] row, at ["margin", "margin"] row, at ["no_margin"] row == Null) | row <- rowsAt ["rows"] answer] `shouldMatchList` [(n 21528, n 7948.80, True), (n 2954, Null, False)]
        rowsAt ["problems"] answer `shouldBe` []
        kept <- ask d "process_summaries" ["agent" .= told.quai, "valued_in" .= told.euro]
        [(at ["process", "name"] row, at ["cost"] row, at ["revenue"] row) | row <- rowsAt ["rows"] kept] `shouldMatchList` [("D1", n 0, n 288), ("D2", n 0, n 54)]

    it "reads a table of what the importer has to pay in euros, under the client's headings, gathered by the party to pay" $ \(d, told) -> do
        void . news d "add_table" $
            [ "name" =: "À payer"
            , "schedule"
                .= object
                    [ "way" =: "provides"
                    , "resource_type_within" .= told.euro
                    , "columns" .= [headed "due" "Échéance", headed "partner" "Fournisseur", headed "remaining" "Reste dû"]
                    , "gathered_by" =: "partner"
                    ]
            ]
        toPay <- tableNamed d "À payer"
        answer <- ask d "read_table" ["table" .= toPay, "agent" .= told.soleil]
        at ["headings"] answer `shouldBe` toJSON ["Échéance" :: Text, "Fournisseur", "Reste dû"]
        at ["agent", "name"] answer `shouldBe` "Soleil Import"
        let groups = rowsAt ["groups"] answer
            total group = sum [amount | [_, _, euros] <- [rowsAt ["totals"] group], Number amount <- map (at ["amount"]) (rowsAt [] euros)]
        -- every party the importer owes euros to, itself never, each once and with the euros left to pay it
        map (at ["by", "item", "name"]) groups `shouldMatchList` ["French State", "Verger du Piémont", "Entrepôts du Quai", "Océan Transit"]
        -- and in all what its schedule says it still provides in euros
        falling <- ask d "agent_schedule" ["agent" .= told.soleil]
        sum (map total groups) `shouldBe` sum [left | line <- rowsAt ["lines"] falling, at ["way"] line == "provides", at ["resource_type", "name"] line == "Euro", Number left <- [at ["left"] line]]
        -- read for the keeper, the same table lists what the keeper has to pay, not what the importer does
        kept <- ask d "read_table" ["table" .= toPay, "agent" .= told.quai]
        map (at ["by", "item", "name"]) (rowsAt ["groups"] kept) `shouldNotContain` ["Entrepôts du Quai"]
        refused d "read_table" ["table" .= told.euro, "agent" .= told.soleil] `shouldReturn` Just "not found"
        -- a table that follows the contract its reader gives: the volume of that customer and what is left to call
        followed <- ask d "follow_ups" ["agent" .= told.soleil]
        sale <- case [at ["contract", "id"] row | row <- rowsAt ["rows"] followed, at ["commitment"] row == toJSON told.givreVolume] of
            [contract] -> pure contract
            contracts -> fail ("expected the volume in one contract, found " <> show (length contracts))
        _ <-
            write
                d
                "add_table"
                [ "name" =: "Volumes"
                , "follow_ups" .= object ["contract_at_reading" .= True, "way" =: "provides", "columns" .= [headed "partner" "Client", headed "promised" "Promis", headed "left_to_call" "Reste à appeler"]]
                ]
        volumes <- tableNamed d "Volumes"
        at ["tables"] <$> ask d "list_tables" ["named" =: "Volumes"] `shouldReturn` toJSON [object ["id" .= volumes, "name" =: "Volumes", "needs_contract" .= True]]
        stands <- ask d "read_table" ["table" .= volumes, "agent" .= told.soleil, "with" .= sale]
        [[at ["item", "name"] client, at ["amount"] promised_, at ["amount"] left] | group <- rowsAt ["groups"] stands, [client, promised_, left] <- map (rowsAt ["cells"]) (rowsAt ["rows"] group)]
            `shouldBe` [["Givre et Fils", n 9000, n 1800]]
        -- it names the contract it is about, and a table read for the agent alone names none
        (at ["with", "id"] stands, at ["with"] answer) `shouldBe` (sale, Null)
        refused d "read_table" ["table" .= volumes, "agent" .= told.soleil] `shouldReturn` Just "invalid input"
        refused d "read_table" ["table" .= volumes, "agent" .= told.soleil, "with" .= told.soleil] `shouldReturn` Just "not found"
        -- a line of what the customer owes opens where its contract stands
        _ <-
            write
                d
                "add_table"
                ["name" =: "À recevoir", "schedule" .= object ["way" =: "receives", "columns" .= [headed "partner" "Client", headed "remaining" "Reste dû"], "opens" .= volumes]]
        toReceive <- tableNamed d "À recevoir"
        owed <- ask d "read_table" ["table" .= toReceive, "agent" .= told.soleil]
        [at ["opens"] row | group <- rowsAt ["groups"] owed, row <- rowsAt ["rows"] group, [client, _] <- [rowsAt ["cells"] row], at ["item", "name"] client == "Givre et Fils"]
            `shouldSatisfy` (\opened -> not (null opened) && all (== object ["table" .= volumes, "with" .= sale]) opened)
        -- a row has only its contract to open a table with: a table read for the agent alone cannot be opened
        refused d "add_table" ["name" =: "Rien", "schedule" .= object ["columns" .= [headed "due" "Échéance"], "opens" .= toPay]] `shouldReturn` Just "invalid input"
        refused d "add_table" ["name" =: "Rien", "schedule" .= object ["columns" .= [headed "due" "Échéance"], "opens" .= told.soleil]] `shouldReturn` Just "not found"
        -- the table that was opened is taken back: the rows open nothing, and the table says why
        _ <- write d "remove_table" ["table" .= volumes]
        orphaned <- ask d "read_table" ["table" .= toReceive, "agent" .= told.soleil]
        [at ["opens"] row | group <- rowsAt ["groups"] orphaned, row <- rowsAt ["rows"] group] `shouldSatisfy` all (== Null)
        [said | String said <- rowsAt ["problems"] orphaned] `shouldSatisfy` any ("open the table" `T.isInfixOf`)
        _ <- write d "remove_table" ["table" .= toReceive]
        refused d "read_table" ["table" .= toPay, "agent" .= told.soleil, "with" .= sale] `shouldReturn` Just "invalid input"
        refused d "add_table" ["name" =: "Rien", "follow_ups" .= object ["contract" .= sale, "contract_at_reading" .= True, "columns" .= [headed "due" "Échéance"]]] `shouldReturn` Just "invalid input"
        -- a currency where a kind of partner is expected would keep no row at all
        refused d "add_table" ["name" =: "Rien", "schedule" .= object ["partner_within" .= told.euro, "columns" .= [headed "due" "Échéance"]]] `shouldReturn` Just "invalid input"

    it "reads a table of the deals with their cost and their margin, totalled, and takes it back" $ \(d, told) -> do
        void . news d "add_table" $
            ["name" =: "Affaires", "processes" .= object ["valued_in" .= told.euro, "columns" .= [headed "process" "Affaire", headed "cost" "Coût", headed "margin" "Marge"]]]
        deals <- tableNamed d "Affaires"
        answer <- ask d "read_table" ["table" .= deals, "agent" .= told.soleil]
        [(at ["item", "name"] deal, at ["amount"] cost, at ["amount"] margin) | group <- rowsAt ["groups"] answer, [deal, cost, margin] <- map (rowsAt ["cells"]) (rowsAt ["rows"] group)]
            `shouldMatchList` [("D1", n 21528, n 7948.80), ("D2", n 2954, Null)]
        [map (map (at ["amount"]) . rowsAt []) (rowsAt ["totals"] group) | group <- rowsAt ["groups"] answer] `shouldBe` [[[], [n 24482], [n 7948.80]]]
        refused d "add_table" ["name" =: "Rien"] `shouldReturn` Just "invalid input"
        void (news d "remove_table" ["table" .= deals])
        rowsAt ["tables"] <$> ask d "list_tables" ["named" =: "Affaires"] `shouldReturn` []

    it "sums up the second deal, of which nothing is sold yet" $ \(d, told) -> do
        answer <- ask d "process_summary" ["process" .= told.d2, "agent" .= told.soleil, "valued_in" .= told.euro]
        (at ["cost"] answer, at ["margin"] answer, at ["no_margin"] answer /= Null) `shouldBe` (n 2954, Null, True)

    it "follows each part of a purchase: what its term was to make due, what it made due, what is to come" $ \(d, _) -> do
        let called kind name = filter ((== name) . at ["name"]) . rowsAt ["items"] <$> ask d "list_items" ["kind" =: (kind :: Text)]
        [contract] <- called "contract" "Purchase from Ratna Orchards"
        [dollar] <- called "resource_type" "US dollar"
        let parts day = do
                answer <- ask d "term_progress" (["contract" .= at ["id"] contract, "resource_type" .= at ["id"] dollar] <> ["as_of" .= (day :: Text) | day /= ""])
                pure (sort [(at ["ratio"] row, at ["planned"] row, at ["made"] row, at ["to_come"] row, at ["due"] row, at ["left"] row) | row <- rowsAt ["terms"] answer])
        -- once ordered and before shipment: the 30 % are due, and paid that day, the 70 % wait for what fires them
        parts "2026-03-05" `shouldReturn` [(n 0.3, n 7380, n 7380, n 0, n 7380, n 0), (n 0.7, n 17220, n 0, n 17220, n 0, n 0)]
        (map (\(_, planned, _, _, _, _) -> planned) <$> parts "") `shouldReturn` [n 7380, n 17220]

    it "tells the two parts of a purchase apart: each instalment names the payment term that made it" $ \(d, told) -> do
        rows <- rowsAt ["rows"] <$> ask d "schedule" ["agent" .= told.soleil]
        let parts = Map.toList (Map.fromListWith (+) [(at ["term"] row, amount) | row <- rows, at ["why"] row == "by_term", at ["contract", "name"] row == "Purchase from Ratna Orchards", Just amount <- [parseMaybe parseJSON (at ["amount"] row) :: Maybe Scientific]])
        -- 30 % of the 24,600 $ on order, 70 % after shipment
        map snd parts `shouldMatchList` [7380, 17220]
        map fst parts `shouldNotContain` [Null]
        [at ["term"] row | row <- rows, at ["why"] row /= "by_term"] `shouldSatisfy` all (== Null)

    it "refuses to answer about an agent that is not one, where a wrong identifier would read as nothing due and nothing held" $ \(d, told) -> do
        answers <- for ["schedule", "agent_schedule", "stock"] $ \view -> refused d view ["agent" .= told.euro]
        answers `shouldBe` replicate 3 (Just "not found")

    it "gives the schedule of an invoice, a group of commitments: what it asks for, tax included, and the tax each side owes" $ \(d, told) -> do
        owedOn told.storageInvoice d `shouldReturn` [("Entrepôts du Quai", "French State", n 68.40), ("French State", "Soleil Import", n 68.40), ("Soleil Import", "Entrepôts du Quai", n 410.40)]
        at ["totals"] <$> ask d "schedule" ["agent" .= told.soleil] `shouldReturn` Null
        refused d "schedule" ["group" .= told.soleil] `shouldReturn` Just "not found"

    it "gives the invoice of one call on a volume what that call asks for, not what the whole volume does" $ \(d, told) -> do
        kind <- new d "add_group_type" ["name" =: "Sales invoice", "one_per_item" .= False]
        firstInvoice <- new d "add_group" ["name" =: "Delivery of 6 May", "type" .= kind, "holds" =: "commitment"]
        -- what the buyer owes and that no sales invoice asks for yet: the delivery of 6 May leaves that list once it is invoiced
        let toInvoice = (\answer -> sort [at ["amount"] row | row <- rowsAt ["rows"] answer, at ["provider", "name"] row == "Givre et Fils"]) <$> ask d "schedule" ["agent" .= told.soleil, "outside" .= kind]
        uninvoiced <- toInvoice
        uninvoiced `shouldContain` [n 10919.25]
        for_ (take 1 told.calls) $ \call -> write d "put_in_group" ["item" .= call, "group" .= firstInvoice]
        toInvoice `shouldReturn` filter (/= n 10919.25) uninvoiced
        refused d "schedule" ["outside" .= firstInvoice] `shouldReturn` Just "not found"
        owedOn firstInvoice d `shouldReturn` [("French State", "Givre et Fils", n 569.25), ("Givre et Fils", "Soleil Import", n 10919.25), ("Soleil Import", "French State", n 569.25)]

    it "refuses the schedule of a group that holds neither commitments nor events, which would read as nothing due" $ \(d, _) -> do
        kind <- new d "add_group_type" ["name" =: "Region", "one_per_item" .= True]
        region <- new d "add_group" ["name" =: "North", "type" .= kind, "holds" =: "agent"]
        refused d "schedule" ["group" .= region] `shouldReturn` Just "invalid input"

    it "sends who follows up a tax back to the schedule, which follows the commitments terms create" $ \(d, told) -> do
        rows <- rowsAt ["rows"] <$> ask d "schedule" ["agent" .= told.france]
        let taxes = [at ["commitment"] row | row <- rows, at ["why"] row == "created_by_term"]
        taxes `shouldNotBe` []
        for (take 1 taxes) (\tax -> refused d "follow_up" ["commitment" .= tax]) `shouldReturn` [Just "unprocessable"]

    it "lets a term hold through its last day" $ \(d, told) -> do
        written <- write d "add_payment_term" ["contract_type" .= told.terms, "on" .= fires "committed" told.ordered, "ratio" .= n 1, "round_to" .= n 0.01, "base" =: "before_additions", "due" .= ([] :: [Value]), "ended" =: "2026-06-30"]
        [at ["ended"] term | fact <- written, term <- rowsAt ["load", "terms"] (toJSON fact), at ["ended"] term /= Null] `shouldBe` [toJSON (startOf (fromGregorian 2026 7 1))]

    it "refuses a delivery to Givre et Fils of more than it called" $ \(d, told) ->
        refused d "record_event" told.beyondCall `shouldReturn` Just "unprocessable"

    it "refuses kesar purée delivered for a commitment that promises alphonso purée" $ \(d, told) ->
        refused d "record_event" told.otherPurée `shouldReturn` Just "unprocessable"

    it "refuses goods handed over by an agent the type of the event does not let provide" $ \(d, told) -> do
        keeper <- new d "add_type" ["kind" =: "agent_type", "name" =: "Warehouse keeper"]
        out <- new d "add_event_type" ["name" =: "Hand-over out of a warehouse", "hands_over" =: "control", "providers" .= keeper]
        refused d "record_event" ["type" .= out, "provider" .= told.soleil, "receiver" .= told.quai, "resource" .= told.euro, "quantity" .= n 1, "on" =: "2026-06-20"]
            `shouldReturn` Just "unprocessable"

    it "refuses a payment said to answer something that is no commitment" $ \(d, told) ->
        refused d "record_event" ["type" .= told.payment, "provider" .= told.soleil, "receiver" .= told.quai, "resource" .= told.euro, "quantity" .= n 1, "on" =: "2026-06-20", "fulfils" .= [object ["commitment" .= told.d1, "quantity" .= n 1]]]
            `shouldReturn` Just "unprocessable"

    it "refuses a step to a day that is in no month" $ \(d, told) ->
        refused d "add_payment_term" ["contract_type" .= told.terms, "on" .= fires "committed" told.ordered, "ratio" .= n 1, "round_to" .= n 0.01, "base" =: "before_additions", "due" .= [nextDayOfMonth 40]]
            `shouldReturn` Just "invalid input"

    it "refuses a number too large to be a quantity, and an event of something that does not exist" $ \(d, told) -> do
        huge <- refused d "add_resource" ["name" =: "Too much", "type" .= told.euro, "quantity" .= n 1e999]
        nowhere <- refused d "record_event" ["type" .= told.euro, "provider" .= told.soleil, "receiver" .= told.quai, "resource" .= told.soleil, "quantity" .= n 1, "on" =: "2026-06-01"]
        (huge, nowhere) `shouldBe` (Just "invalid input", Just "not found")

    it "takes a credit note for storage handed back to the keeper, under an event type that says so: the deal costs less and the tax goes back to the State" $ \(d, told) -> do
        -- after every example that reads the figures before the credit; only the price lowered, below, comes after and builds on it
        told.credited
        deal <- ask d "process_summary" ["process" .= told.d1, "agent" .= told.soleil, "valued_in" .= told.euro]
        (at ["cost"] deal, at ["revenue"] deal, map (at ["value"]) (rowsAt ["given_back"] deal)) `shouldBe` (n 21492, n 16560, [n 36])
        rowsAt ["taken_back"] deal `shouldBe` []
        map (\field -> at ["margin", field] deal) ["bought", "unit_cost", "cost_of_sold", "margin"] `shouldBe` [n 18000, n 1.194, n 8596.80, n 7963.20]
        towards <- ask d "position" ["agent" .= told.soleil, "towards" .= told.france]
        [(at ["owes"] row, at ["is_owed"] row) | row <- rowsAt ["rows"] towards, at ["month"] row == "2026-06"] `shouldBe` [(n 188.70, n 249.90)]
        -- on 1 July like its invoice
        falling <- ask d "agent_schedule" ["agent" .= told.soleil]
        [(way, amount) | (due, currency, way, amount) <- cash falling, due == "2026-07-01", currency == "Euro"] `shouldMatchList` [("provides", n 410.40), ("receives", n 43.20)]
        -- put in the group of its invoice, the credit note shows beside it, with the tax it takes back on each side
        -- and each total says what is left of it once what is left the other way is taken off: 367.20 are left to pay on the invoice
        netOn told.storageInvoice d
            `shouldReturn` [ ("Entrepôts du Quai", "French State", n 68.40, n 61.20)
                           , ("Entrepôts du Quai", "Soleil Import", n 43.20, n (-367.20))
                           , ("French State", "Entrepôts du Quai", n 7.20, n (-61.20))
                           , ("French State", "Soleil Import", n 68.40, n 61.20)
                           , ("Soleil Import", "Entrepôts du Quai", n 410.40, n 367.20)
                           , ("Soleil Import", "French State", n 7.20, n (-61.20))
                           ]

    it "lowers the price of a lot with no goods coming back: the deal costs 540 € less, and the importer owns as much purée as owned" $ \(d, told) -> do
        -- after the credit note, which the figures below include
        let purée = fmap (\answer -> [(at ["resource", "name"] row, at ["owns"] row) | row <- rowsAt ["rows"] answer, at ["counted_in", "name"] row `elem` ["Alphonso mango purée", "Kesar mango purée"]]) (ask d "stock" ["agent" .= told.soleil, "as_of" =: "2026-06-30"])
        owned <- purée
        told.lowered
        deal <- ask d "process_summary" ["process" .= told.d1, "agent" .= told.soleil, "valued_in" .= told.euro]
        (at ["cost"] deal, at ["revenue"] deal) `shouldBe` (n 20952, n 16560)
        map (\field -> at ["margin", field] deal) ["bought", "unit_cost", "cost_of_sold", "margin"] `shouldBe` [n 18000, n 1.164, n 8380.80, n 8179.20]
        purée `shouldReturn` owned
        owned `shouldMatchList` [("A-01", n 10800), ("K-01", n 2000)]
        falling <- ask d "agent_schedule" ["agent" .= told.soleil]
        [(way, amount) | (due, currency, way, amount) <- cash falling, due == "2026-07-22", currency == "Euro"] `shouldBe` [("receives", n 540)]
