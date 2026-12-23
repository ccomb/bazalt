{-# LANGUAGE OverloadedStrings #-}

{- | What an assistant enters waits for a yes (ADR 0035): a fruit importer
lets an assistant read the invoices of its carrier, and checks what it
proposes before it counts.
-}
module StatusSpec (spec) where

import Commitment.Commitment qualified as Commitment (Commitment (..))
import Commitment.Fulfilment (Fulfilment (Fulfilment))
import Control.Monad (void)
import Data.Aeson (Value (Null), object, toJSON, (.=))
import Data.Foldable (for_)
import Data.List (sort, sortOn)
import Data.Scientific (Scientific)
import Data.Traversable (for)
import Data.UUID qualified as UUID
import Desk
import Event.Event qualified as Event (Event (..))
import Expression (Expression (Leaf))
import Expression.Observable (Observable (Constant, Variable))
import Group.Group (Group (Group))
import Payload (Payload (AddedCommitment, AddedEvent, DefinedGroup, Fulfilled))
import Scope (Scope (HasType))
import Status (Born (Auto, Proposed))
import Test.Hspec
import Type (Type (TType))
import Typed.Type qualified as TType

spec :: Spec
spec = describe "what an assistant enters" $ do
    it "waits for a yes before the views count it, stays in the journal when the answer is no, and counts at once when it is entered as auto" $ do
        d <- desk
        company <- new d "add_type" ["kind" =: "agent_type", "name" =: "Company"]
        [soleil, ocean, assistant] <- for ["Soleil Import", "Océan Transit", "Assistant"] $ \name -> new d "add_item" ["kind" =: "agent", "name" =: name, "type" .= company]
        [euro, freight] <- for ["Euro", "Sea freight"] $ \name -> new d "add_type" ["kind" =: "resource_type", "name" =: name]
        carried <- new d "add_event_type" ["name" =: "Freight carried", "hands_over" =: "rights"]
        paid <- new d "add_event_type" ["name" =: "Payment", "hands_over" =: "rights"]
        [order, owed] <- for ["Order of a service", "Money owed"] $ \name -> new d "add_commitment_type" ["name" =: name]
        plain <- new d "add_contract_type" ["name" =: "No particular terms", "reach" =: "own_contracts"]
        let proposing = by assistant (Just Proposed) d
            toPay = (\answer -> sort [at ["amount"] line | line <- rowsAt ["rows"] answer, at ["receiver", "id"] line == toJSON ocean]) <$> ask d "schedule" ["agent" .= soleil]
            marked = (\answer -> sort [(at ["status"] item, at ["kind"] item, at ["counts"] item) | item <- rowsAt ["items"] answer]) <$> ask d "list_statuses" []
            heldBy item = (\answer -> [(at ["kind"] h, at ["type", "name"] h, at ["moves", "provider", "name"] h, at ["moves", "quantity"] h, at ["moves", "day"] h) | i <- rowsAt ["items"] answer, at ["id"] i == toJSON item, h <- rowsAt ["held_by"] i]) <$> ask d "list_statuses" []
            exchange desk_ contract amount = news desk_ "agree_exchange" ["contract" .= contract, "agreed" =: "2026-03-20", "given" .= promise order (ocean, soleil) freight 1 "2026-03-25", "in_return" .= promise owed (soleil, ocean) euro amount "2026-04-24"]
            row status kind counts = (toJSON (status :: String), toJSON (kind :: String), toJSON counts) :: (Value, Value, Value)
        -- how a contract is named is configuration: a person entered one before the assistant does
        february <- new d "add_item" ["kind" =: "contract", "name" =: "Freight of February", "type" .= plain]
        -- the assistant reads an invoice of 2,000 € and enters its contract, its exchange and the freight carried: nothing is to pay yet
        contract <- new proposing "add_item" ["kind" =: "contract", "name" =: "Freight of March", "type" .= plain]
        [given, back] <- exchange proposing contract 2000
        done <- new proposing "record_event" ["type" .= carried, "provider" .= ocean, "receiver" .= soleil, "resource" .= freight, "quantity" .= n 1, "on" =: "2026-03-25", "fulfils" .= [object ["commitment" .= given]]]
        toPay `shouldReturn` []
        entries <- rowsAt ["items"] <$> ask d "list_statuses" []
        map (at ["entered_by"]) entries `shouldBe` replicate 4 (object ["id" .= assistant, "name" =: "Assistant"])
        map (at ["entered_at"]) entries `shouldNotContain` [Null]
        marked `shouldReturn` [row "proposed" "commitment" False, row "proposed" "commitment" False, row "proposed" "contract" False, row "proposed" "event" False]
        -- each says what it holds: the freight and the 2,000 € of March, each on its day, all under the same contract
        [(at ["kind"] i, at ["type", "name"] i, map (at ["name"]) (rowsAt ["contracts"] i), at ["moves", "provider", "name"] i, at ["moves", "resource_type", "name"] i, at ["moves", "quantity"] i, at ["moves", "day"] i) | i <- sortOn (show . at ["type", "name"]) entries]
            `shouldBe` [ ("event", "Freight carried", ["Freight of March"], "Océan Transit", "Sea freight", n 1, "2026-03-25")
                       , ("commitment", "Money owed", ["Freight of March"], "Soleil Import", "Euro", n 2000, "2026-04-24")
                       , ("contract", "No particular terms", ["Freight of March"], Null, Null, Null, Null)
                       , ("commitment", "Order of a service", ["Freight of March"], "Océan Transit", "Sea freight", n 1, "2026-03-25")
                       ]
        -- who only proposes cannot say yes, nor change what counts; and only an event, a commitment or a contract has a status
        refused proposing "validate_item" ["id" .= contract] `shouldReturn` Just "unprocessable"
        refused proposing "remove_item" ["kind" =: "contract", "id" .= february] `shouldReturn` Just "unprocessable"
        refused d "validate_item" ["id" .= assistant] `shouldReturn` Just "unprocessable"
        -- the accountant says yes to the line: its commitments and its contract follow
        void $ write d "validate_item" ["id" .= done]
        toPay `shouldReturn` [n 2000]
        marked `shouldReturn` [row "validated" "commitment" True, row "validated" "commitment" True, row "validated" "contract" True, row "validated" "event" True]
        -- the assistant proposes the payment it read on a bank line; reading the line again, it is told the debt is already paid by what waits
        let payment = ["type" .= paid, "provider" .= soleil, "receiver" .= ocean, "resource" .= euro, "quantity" .= n 2000, "on" =: "2026-04-24", "fulfils" .= [object ["commitment" .= back]]]
        twice <- new proposing "record_event" payment
        refused proposing "record_event" payment `shouldReturn` Just "unprocessable"
        -- the accountant enters the payment by hand: what is only proposed does not close the debt
        void $ new d "record_event" payment
        -- the proposal would now pay the debt a second time: it cannot count, and the accountant says no to it
        refused d "validate_item" ["id" .= twice] `shouldReturn` Just "unprocessable"
        void $ write d "cancel_item" ["id" .= twice]
        marked >>= (`shouldContain` [row "cancelled" "event" False])
        -- what counts and is fulfilled cannot be cancelled, as it could not be taken back
        refused d "cancel_item" ["id" .= given] `shouldReturn` Just "unprocessable"
        -- and the list says what to say no to first: for the order, the freight carried and the money owed in return; for the freight, nothing
        heldBy given `shouldReturn` [("event", "Freight carried", "Océan Transit", n 1, "2026-03-25"), ("commitment", "Money owed", "Soleil Import", n 2000, "2026-04-24")]
        heldBy done `shouldReturn` []
        -- a contract that counts is cancelled with its exchange, when nothing was done yet
        [_, later] <- exchange d february 500
        toPay >>= (`shouldContain` [n 500])
        void $ write d "cancel_item" ["id" .= february]
        toPay >>= (`shouldNotContain` [n 500])
        marked >>= (`shouldContain` [row "cancelled" "contract" False])
        refused d "validate_item" ["id" .= later] `shouldReturn` Just "unprocessable"
        -- once trusted, the assistant enters as auto: its entries count at once and are still told apart
        [_, trusted] <- exchange (by assistant (Just Auto) d) contract 300
        toPay >>= (`shouldContain` [n 300])
        marked >>= (`shouldContain` [row "auto" "commitment" True])
        void $ write d "validate_item" ["id" .= trusted]
        toPay >>= (`shouldContain` [n 300])
        -- a contract whose terms add a levy of 10 % to the freight: the assistant proposes it whole, and the 1,100 € of its payment fulfil the debt, levy included, since the freight it proposed fires the levy
        levied <- new d "add_contract_type" ["name" =: "A levy of 10 %", "reach" =: "own_contracts"]
        void $ write d "add_price_addition" ["contract_type" .= levied, "on" .= fires "fulfilled" carried, "ratio" .= n 0.1, "round_to" .= n 0.01]
        may <- new proposing "add_item" ["kind" =: "contract", "name" =: "Freight of May", "type" .= levied]
        [givenMay, backMay] <- exchange proposing may 1000
        doneMay <- new proposing "record_event" ["type" .= carried, "provider" .= ocean, "receiver" .= soleil, "resource" .= freight, "quantity" .= n 1, "on" =: "2026-05-25", "fulfils" .= [object ["commitment" .= givenMay]]]
        paidMay <- new proposing "record_event" ["type" .= paid, "provider" .= soleil, "receiver" .= ocean, "resource" .= euro, "quantity" .= n 1100, "on" =: "2026-06-24", "fulfils" .= [object ["commitment" .= backMay, "quantity" .= n 1100]]]
        -- a yes to the payment alone is refused: while the freight only waits, the levy is not owed and 1,100 € are too much
        refused d "validate_item" ["id" .= paidMay] `shouldReturn` Just "unprocessable"
        -- one yes to the freight carries its order, the debt and their contract; the payment then counts in full
        void $ write d "validate_item" ["id" .= doneMay]
        marked >>= (`shouldNotContain` [row "proposed" "contract" False])
        marked >>= (`shouldNotContain` [row "proposed" "commitment" False])
        void $ write d "validate_item" ["id" .= paidMay]
        marked >>= (`shouldNotContain` [row "proposed" "event" False])
        -- the assistant proposes a volume and a call made within it: a yes to the volume does not carry the call, which nobody looked at
        [volume, _] <- exchange proposing contract 900
        called <- new proposing "add_call" ["within" .= volume, "type" .= order, "quantity" .= n 1, "agreed" =: "2026-03-21", "due" =: "2026-03-25"]
        void $ write d "validate_item" ["id" .= volume]
        marked >>= (`shouldContain` [row "proposed" "commitment" False])
        void $ write d "validate_item" ["id" .= called]
        marked >>= (`shouldNotContain` [row "proposed" "commitment" False])
        -- a contract that counts is cancelled with its volume and the call made within it
        july <- new d "add_item" ["kind" =: "contract", "name" =: "Freight of July", "type" .= plain]
        [volumeJuly, _] <- exchange d july 700
        void $ new d "add_call" ["within" .= volumeJuly, "type" .= order, "quantity" .= n 1, "agreed" =: "2026-03-21", "due" =: "2026-03-25"]
        toPay >>= (`shouldContain` [n 700])
        void $ write d "cancel_item" ["id" .= july]
        toPay >>= (`shouldNotContain` [n 700])

    it "is listed to be checked for the agent it concerns, under the contract it belongs to, until a person answers" $ do
        d <- desk
        company <- new d "add_type" ["kind" =: "agent_type", "name" =: "Company"]
        [soleil, givre, ocean, coldStore, france, assistant] <- for ["Soleil Import", "Glaces Givre", "Océan Transit", "Cold store", "French State", "Assistant"] $ \name -> new d "add_item" ["kind" =: "agent", "name" =: name, "type" .= company]
        [euro, puree] <- for ["Euro", "kg of mango purée"] $ \name -> new d "add_type" ["kind" =: "resource_type", "name" =: name]
        [delivered, paid] <- for ["Delivery", "Payment"] $ \name -> new d "add_event_type" ["name" =: name, "hands_over" =: "rights"]
        handed <- new d "add_event_type" ["name" =: "Handed to be kept", "hands_over" =: "control"]
        [order, owed, vat] <- for ["Order of goods", "Money owed", "VAT owed"] $ \name -> new d "add_commitment_type" ["name" =: name]
        plain <- new d "add_contract_type" ["name" =: "No particular terms", "reach" =: "own_contracts"]
        law <- new d "add_contract_type" ["name" =: "Tax law", "reach" =: "every_exchange"]
        void $ write d "add_created_commitment" ["contract_type" .= law, "on" .= fires "fulfilled" delivered, "type" .= vat, "provider" .= the "provider", "receiver" .= named france, "ratio" .= n 0.1, "round_to" .= n 0.01, "base" =: "before_additions", "due" .= [endOfMonth]]
        let proposing = by assistant (Just Proposed) d
            trusted = by assistant (Just Auto) d
            contractOf desk_ name = new desk_ "add_item" ["kind" =: "contract", "name" =: name, "type" .= plain]
            sale contract (from, to) kilos = ["contract" .= contract, "agreed" =: "2026-05-02", "given" .= promise order (from, to) puree kilos "2026-06-10", "in_return" .= promise owed (to, from) euro (kilos * 3) "2026-07-10"]
            sells desk_ contract between_ = news desk_ "agree_exchange" . sale contract between_
            moves desk_ type_ (from, to) what quantity commitments = new desk_ "record_event" ["type" .= type_, "provider" .= from, "receiver" .= to, "resource" .= what, "quantity" .= n quantity, "on" =: "2026-06-10", "fulfils" .= [object ["commitment" .= c, "quantity" .= n part] | (c, part) <- commitments :: [(Value, Scientific)]]]
            toCheck asked = ask d "list_statuses" (("to_check" .= True) : asked)
            said answer = sort [(at ["type", "name"] i, map (at ["name"]) (rowsAt ["contracts"] i), at ["counts"] i) | i <- rowsAt ["items"] answer]
            line type_ contracts counts = (type_, contracts, toJSON (counts :: Bool)) :: (Value, [Value], Value)
        -- a person entered the order of May and delivered it: nothing to check, and 300 € of VAT are owed
        may <- contractOf d "Order of May"
        [soldMay, owedMay] <- sells d may (soleil, givre) 1000
        void $ moves d delivered (soleil, givre) puree 1000 [(toJSON soldMay, 1000)]
        said <$> toCheck ["agent" .= soleil] `shouldReturn` []
        -- the assistant proposes the order of June, and one payment for May and June
        june <- contractOf proposing "Order of June"
        [_, owedJune] <- sells proposing june (soleil, givre) 500
        void $ moves proposing paid (givre, soleil) euro 4500 [(toJSON owedMay, 3000), (toJSON owedJune, 1500)]
        -- it proposes a contract that promises nothing yet
        july <- contractOf proposing "Order of July"
        -- trusted, it pays the VAT of May, which no fact promises, and enters a delivery nobody ordered
        due <- rowsAt ["rows"] <$> ask d "schedule" ["agent" .= france]
        for_ due $ \row -> moves trusted paid (soleil, france) euro 300 [(at ["commitment"] row, 300)]
        void $ moves trusted delivered (soleil, givre) puree 20 []
        -- what the carrier hands to the cold store, and what they sell each other, is not for the importer to check: it is told that something is left out
        void $ moves trusted handed (ocean, coldStore) puree 20 []
        between <- contractOf trusted "Storage of June"
        void $ sells trusted between (coldStore, ocean) 1
        mine <- toCheck ["agent" .= soleil]
        said mine
            `shouldBe` sort
                [ line "Delivery" [] True
                , line "Money owed" ["Order of June"] False
                , line "No particular terms" ["Order of July"] False
                , line "No particular terms" ["Order of June"] False
                , line "Order of goods" ["Order of June"] False
                , line "Payment" ["Order of June", "Order of May"] False
                , line "Payment" ["Order of May"] True
                ]
        (at ["agent", "name"] mine, at ["left_out"] mine) `shouldBe` ("Soleil Import", n 4)
        everyone <- toCheck []
        (length (rowsAt ["items"] everyone), at ["left_out"] everyone) `shouldBe` (11, n 0)
        refused d "list_statuses" ["agent" .= may] `shouldReturn` Just "not found"
        -- once a person said yes to one and no to another, neither is to check, and the list of every status still gives them
        void $ write d "validate_item" ["id" .= june]
        void $ write d "cancel_item" ["id" .= july]
        (map (\(type_, contracts, _) -> (type_, contracts)) . said <$> toCheck ["agent" .= soleil]) `shouldReturn` sort [("Delivery", []), ("Payment", ["Order of June", "Order of May"]), ("Payment", ["Order of May"])]
        (length . rowsAt ["items"] <$> ask d "list_statuses" []) `shouldReturn` 11
        -- a person says yes to a payment of 200 €: written again at 2,000 €, it is to check again
        [small] <- (\facts -> [e | AddedEvent e <- facts]) <$> write trusted "record_event" ["type" .= paid, "provider" .= soleil, "receiver" .= ocean, "resource" .= euro, "quantity" .= n 200, "on" =: "2026-06-11"]
        let toCheckOf item = (\answer -> [at ["moves", "quantity"] i | i <- rowsAt ["items"] answer, at ["id"] i == toJSON (Event.uuid item)]) <$> toCheck []
        void $ write d "validate_item" ["id" .= Event.uuid small]
        toCheckOf small `shouldReturn` []
        void $ write trusted "write_facts" ["facts" .= [AddedEvent small{Event.qty = Leaf (Constant "2000")}]]
        toCheckOf small `shouldReturn` [n 2000]
        -- the money owed for August was wrong: it is cancelled and agreed again, and the VAT of August, paid since, still belongs to its contract
        august <- contractOf d "Order of August"
        [sold, wrong] <- (\facts -> [c | AddedCommitment c <- facts]) <$> write d "agree_exchange" (sale august (soleil, givre) 100)
        void $ moves d delivered (soleil, givre) puree 100 [(toJSON (Commitment.uuid sold), 100)]
        void $ write d "cancel_item" ["id" .= Commitment.uuid wrong]
        void $ write d "write_facts" ["facts" .= [AddedCommitment wrong{Commitment.uuid = UUID.fromWords 0 0 0 1}]]
        late <- filter ((== n 30) . at ["amount"]) . rowsAt ["rows"] <$> ask d "schedule" ["agent" .= france]
        for_ late $ \row -> moves trusted paid (soleil, france) euro 30 [(at ["commitment"] row, 30)]
        toCheck [] >>= (`shouldContain` [line "Payment" ["Order of August"] True]) . said
        -- a delivery whose weight was left out is listed without its quantity, and the answer says why
        [weighed] <- (\facts -> [e | AddedEvent e <- facts]) <$> write trusted "record_event" ["type" .= delivered, "provider" .= soleil, "receiver" .= givre, "resource" .= puree, "quantity" .= n 30, "on" =: "2026-06-11"]
        void $ write trusted "write_facts" ["facts" .= [AddedEvent weighed{Event.uuid = UUID.nil, Event.qty = Leaf (Variable "Quantity" "")}]]
        unweighed <- toCheck []
        [at ["moves", "quantity"] item | item <- rowsAt ["items"] unweighed, at ["id"] item == toJSON UUID.nil] `shouldBe` [Null]
        length (rowsAt ["problems"] unweighed) `shouldBe` 1
        -- entered by a person for an order of the assistant, it is not to be checked, but the order names it: the answer says of it too why its quantity is missing
        october <- contractOf trusted "Order of October"
        [ordered, _] <- sells trusted october (soleil, givre) 100
        let byHand = UUID.fromWords 0 0 0 2
        void $ write d "write_facts" ["facts" .= [AddedEvent weighed{Event.uuid = byHand, Event.qty = Leaf (Variable "Quantity" "")}, Fulfilled (Fulfilment byHand ordered 30)]]
        holding <- toCheck []
        [at ["moves", "quantity"] holder | item <- rowsAt ["items"] holding, at ["id"] item == toJSON ordered, holder <- rowsAt ["held_by"] item, at ["id"] holder == toJSON byHand] `shouldBe` [Null]
        length (rowsAt ["problems"] holding) `shouldBe` 2

    it "enters the document it read as a group, whose lines wait until a person checked them" $ do
        d <- desk
        company <- new d "add_type" ["kind" =: "agent_type", "name" =: "Company"]
        [soleil, givre, assistant] <- for ["Soleil Import", "Glaces Givre", "Assistant"] $ \name -> new d "add_item" ["kind" =: "agent", "name" =: name, "type" .= company]
        puree <- new d "add_type" ["kind" =: "resource_type", "name" =: "kg of mango purée"]
        delivered <- new d "add_event_type" ["name" =: "Delivery", "hands_over" =: "rights"]
        documents <- new d "add_group_type" ["name" =: "Document", "one_per_item" .= True]
        notes <- new d "add_group_type" ["name" =: "Delivery note", "one_per_item" .= True, "parent" .= documents]
        scale <- new d "add_group_type" ["name" =: "Scale", "one_per_item" .= True]
        void $ new d "add_group" ["name" =: "Step 7", "type" .= scale, "holds" =: "agent"]
        states <- new d "add_group_type" ["name" =: "State of a document", "one_per_item" .= True]
        draft <- new d "add_group" ["name" =: "Draft", "type" .= states, "holds" =: "group"]
        let proposing = by assistant (Just Proposed) d
            delivery desk_ kilos = new desk_ "record_event" ["type" .= delivered, "provider" .= soleil, "receiver" .= givre, "resource" .= puree, "quantity" .= n kilos, "on" =: "2026-06-10"]
            listed = do
                answer <- ask d "list_groups" ["type" .= documents]
                pure [(at ["name"] g, at ["type", "name"] g, map (at ["name"]) (rowsAt ["groups"] g), at ["counting"] g, at ["proposed"] g) | g <- rowsAt ["groups"] answer]
        -- the assistant reads a delivery note of two lines, which a person says is still a draft
        note <- new proposing "add_group" ["name" =: "Note 12", "type" .= notes, "holds" =: "event"]
        -- a group counts at once: where it is sorted is said by a person
        refused proposing "put_in_group" ["item" .= note, "group" .= draft] `shouldReturn` Just "unprocessable"
        void $ write d "put_in_group" ["item" .= note, "group" .= draft]
        [first, second] <- for [1000, 600] (delivery proposing)
        for_ [first, second] $ \line -> write proposing "put_in_group" ["item" .= line, "group" .= note]
        listed `shouldReturn` [("Note 12", "Delivery note", ["Draft"], n 0, n 2)]
        -- a person checks one line and refuses the other
        void $ write d "validate_item" ["id" .= first]
        void $ write d "cancel_item" ["id" .= second]
        listed `shouldReturn` [("Note 12", "Delivery note", ["Draft"], n 1, n 0)]
        -- the assistant still cannot change a group that is there
        refused proposing "write_facts" ["facts" .= [toJSON (DefinedGroup (Group TType.Group note notes Nothing (HasType (TType TType.Agent))))]] `shouldReturn` Just "unprocessable"
        -- a line taken back is no longer a line of the note
        void $ write d "remove_item" ["kind" =: "event", "id" .= first]
        listed `shouldReturn` [("Note 12", "Delivery note", ["Draft"], n 0, n 0)]
        refused d "list_groups" ["type" .= company] `shouldReturn` Just "not found"

    it "is shown by a table that says so, with its status, as if it counted and out of every total" $ do
        d <- desk
        company <- new d "add_type" ["kind" =: "agent_type", "name" =: "Company"]
        [soleil, givre, assistant] <- for ["Soleil Import", "Glaces Givre", "Assistant"] $ \name -> new d "add_item" ["kind" =: "agent", "name" =: name, "type" .= company]
        [euro, puree] <- for ["Euro", "kg of mango purée"] $ \name -> new d "add_type" ["kind" =: "resource_type", "name" =: name]
        delivered <- new d "add_event_type" ["name" =: "Delivery", "hands_over" =: "rights"]
        [order, owed] <- for ["Order of goods", "Money owed"] $ \name -> new d "add_commitment_type" ["name" =: name]
        plain <- new d "add_contract_type" ["name" =: "No particular terms", "reach" =: "own_contracts"]
        let proposing = by assistant (Just Proposed) d
            sells desk_ contract kilos = news desk_ "agree_exchange" ["contract" .= contract, "agreed" =: "2026-05-02", "given" .= promise order (soleil, givre) puree kilos "2026-06-15", "in_return" .= promise owed (givre, soleil) euro (kilos * 3) "2026-07-15"]
        -- a signed order of 3,000 kg, and a contract of 5,000 kg the customer has not signed yet
        signed <- new d "add_item" ["kind" =: "contract", "name" =: "Order of June", "type" .= plain]
        [sold, _] <- sells d signed 3000
        draft <- new proposing "add_item" ["kind" =: "contract", "name" =: "Order of July", "type" .= plain]
        void $ sells proposing draft 5000
        -- the assistant read a delivery note of 1,000 kg for the signed order: nobody checked it yet
        void $ new proposing "record_event" ["type" .= delivered, "provider" .= soleil, "receiver" .= givre, "resource" .= puree, "quantity" .= n 1000, "on" =: "2026-06-10", "fulfils" .= [object ["commitment" .= sold]]]
        let columns = [headed "contract" "Contrat", headed "status" "Statut", headed "promised" "Promis", headed "fulfilled" "Livré"]
            table name more = write d "add_table" ["name" =: name, "follow_ups" .= object (["way" =: "provides", "columns" .= columns] <> more)] *> tableNamed d name
            rows answer = [(at ["item", "name"] contract, at ["status"] status, at ["amount"] promised, at ["amount"] done) | group <- rowsAt ["groups"] answer, row <- rowsAt ["rows"] group, [contract, status, promised, done] <- [rowsAt ["cells"] row]]
            promisedInAll answer = [at ["amount"] total | group <- rowsAt ["groups"] answer, [_, _, totals, _] <- [rowsAt ["totals"] group], total <- rowsAt [] totals]
        refused d "add_table" ["name" =: "Sans statut", "follow_ups" .= object ["proposed_too" .= True, "columns" .= [headed "promised" "Promis"]]] `shouldReturn` Just "invalid input"
        counting <- table "Suivi" []
        waiting <- table "Suivi, avec les propositions" ["proposed_too" .= True]
        -- the table of every day shows the signed order alone, with nothing delivered
        (rows <$> ask d "read_table" ["table" .= counting, "agent" .= soleil]) `shouldReturn` [("Order of June", Null, n 3000, n 0)]
        -- the other shows the draft too, said proposed: its 5,000 kg are in no total, and the delivery that waits is not delivered
        both <- ask d "read_table" ["table" .= waiting, "agent" .= soleil]
        rows both `shouldBe` [("Order of June", Null, n 3000, n 0), ("Order of July", "proposed", n 5000, n 0)]
        promisedInAll both `shouldBe` [n 3000]
        -- gathered by contract, the draft is a group of its own: it has a total per column, each of them empty
        perContract <- table "Suivi par contrat" ["proposed_too" .= True, "gathered_by" =: "contract"]
        gathered <- ask d "read_table" ["table" .= perContract, "agent" .= soleil]
        [[map (at ["amount"]) (rowsAt [] column) | column <- rowsAt ["totals"] group] | group <- rowsAt ["groups"] gathered] `shouldBe` [[[], [], [n 3000], [n 0]], [[], [], [], []]]
        -- a table of one contract reads the draft itself
        ofDraft <- table "Suivi de juillet" ["proposed_too" .= True, "contract" .= draft]
        (rows <$> ask d "read_table" ["table" .= ofDraft, "agent" .= soleil]) `shouldReturn` [("Order of July", "proposed", n 5000, n 0)]
        -- the row of the draft opens a table of its contract that shows what waits, not one that would say the draft is not there
        for_ [([], [True, False]), (["proposed_too" .= True], [True, True])] $ \(more, opening) -> do
            ofContract <- table "Un contrat" (["contract_at_reading" .= True] <> more)
            opener <- table "Suivi qui ouvre un contrat" ["proposed_too" .= True, "opens" .= ofContract]
            opened <- (\answer -> [at ["opens"] row | group <- rowsAt ["groups"] answer, row <- rowsAt ["rows"] group]) <$> ask d "read_table" ["table" .= opener, "agent" .= soleil]
            map (/= Null) opened `shouldBe` opening
            for_ (filter (/= Null) opened) $ \o -> refused d "read_table" ["table" .= at ["table"] o, "with" .= at ["with"] o, "agent" .= soleil] `shouldReturn` Nothing
            for_ [opener, ofContract] $ \made -> write d "remove_table" ["table" .= made]
        -- another draft, and an order proposed under the signed contract, change nothing to it
        other <- new proposing "add_item" ["kind" =: "contract", "name" =: "Order of August", "type" .= plain]
        void $ sells proposing other 2000
        void $ sells proposing signed 400
        (rows <$> ask d "read_table" ["table" .= ofDraft, "agent" .= soleil]) `shouldReturn` [("Order of July", "proposed", n 5000, n 0)]
