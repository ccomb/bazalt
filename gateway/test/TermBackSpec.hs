{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

{- | A term entered by mistake: a tax law entered at 10 % that should be
20 %, taken back and entered again, then corrected in its place once the
tax is paid.
-}
module TermBackSpec (spec) where

import Control.Monad (void)
import Data.Aeson (object, toJSON, (.=))
import Data.Foldable (for_)
import Data.List (sort)
import Data.Traversable (for)
import Desk
import Test.Hspec

spec :: Spec
spec = describe "a term entered by mistake" $ do
    it "is taken back and entered again as long as no event fulfils what it created, and corrected in its place even then" $ do
        d <- desk
        [company, stateType] <- for ["Company", "State"] $ \name -> new d "add_type" ["kind" =: "agent_type", "name" =: name]
        workshop <- new d "add_item" ["kind" =: "agent", "name" =: "The Shared Bench", "type" .= company]
        joinery <- new d "add_item" ["kind" =: "agent", "name" =: "Menuiserie du Port", "type" .= company]
        france <- new d "add_item" ["kind" =: "agent", "name" =: "French State", "type" .= stateType]
        [euro, board] <- for ["Euro", "Oak board"] $ \name -> new d "add_type" ["kind" =: "resource_type", "name" =: name]
        sale <- new d "add_event_type" ["name" =: "Taxed sale", "hands_over" =: "rights"]
        paid <- new d "add_event_type" ["name" =: "Payment", "hands_over" =: "rights"]
        [order, owed, taxOwed] <- for ["Order of goods", "Money owed", "Tax owed"] $ \name -> new d "add_commitment_type" ["name" =: name]
        plain <- new d "add_contract_type" ["name" =: "No particular terms", "reach" =: "own_contracts"]
        law <- new d "add_contract_type" ["name" =: "Tax law", "reach" =: "every_exchange"]
        let tax ratio = taxSince ratio []
            tax' ratio since = taxSince ratio ["since" =: since]
            taxSince ratio more = void . write d "add_created_commitment" $ more <> ["contract_type" .= law, "on" .= fires "fulfilled" sale, "type" .= taxOwed, "provider" .= the "provider", "receiver" .= named france, "ratio" .= n ratio, "round_to" .= n 0.01, "base" =: "before_additions", "due" .= [endOfMonth]]
            termsOf kind = (\answer -> [at ["uuid"] term | item <- rowsAt ["items"] answer, at ["id"] item == toJSON kind, term <- rowsAt ["terms"] item]) <$> ask d "list_items" ["kind" =: "contract_type"]
            owedToState = (\answer -> [(at ["commitment"] row, at ["amount"] row) | row <- rowsAt ["rows"] answer, at ["receiver", "id"] row == toJSON france]) <$> ask d "schedule" ["agent" .= workshop]
            owedAmounts = map snd <$> owedToState
            back term = ["contract_type" .= law, "term" .= term]
            sold name on = do
                contract <- new d "add_item" ["kind" =: "contract", "name" =: name, "type" .= plain]
                news d "agree_exchange" ["contract" .= contract, "agreed" =: on, "given" .= promise order (workshop, joinery) board 10 on, "in_return" .= promise owed (joinery, workshop) euro 270 on] >>= \case
                    [given, _] -> void $ new d "record_event" ["type" .= sale, "provider" .= workshop, "receiver" .= joinery, "resource" .= board, "quantity" .= n 10, "on" =: on, "fulfils" .= [object ["commitment" .= given]]]
                    _ -> fail "an exchange is two commitments"
        -- the tax is entered at 10 %, and a sale of 270 € makes the workshop owe 27 €
        tax 0.1
        sold "Sale of March" "2026-03-14"
        owedAmounts `shouldReturn` [n 27]
        termsOf plain `shouldReturn` []
        -- a payment term entered with the wrong delay is said again in its place, then taken back: the sales have no particular terms
        let delay days more = void . write d "add_payment_term" $ more <> ["contract_type" .= plain, "on" .= fires "fulfilled" sale, "ratio" .= n 1, "round_to" .= n 0.01, "base" =: "with_additions", "due" .= [addDays days]]
            dueToWorkshop = (\answer -> [at ["due"] row | row <- rowsAt ["rows"] answer, at ["receiver", "id"] row == toJSON workshop]) <$> ask d "schedule" ["agent" .= workshop]
        delay 30 []
        dueToWorkshop `shouldReturn` ["2026-04-13"]
        delayed <- termsOf plain
        for_ delayed $ \term -> delay 45 ["replaces" .= term]
        dueToWorkshop `shouldReturn` ["2026-04-28"]
        termsOf plain `shouldReturn` delayed
        for_ delayed $ \term -> void $ write d "remove_term" ["contract_type" .= plain, "term" .= term]
        termsOf plain `shouldReturn` []
        -- it should be 20 %: the term is taken back, by the identifier the list gives, and entered again
        mistaken <- termsOf law
        length mistaken `shouldBe` 1
        for_ mistaken $ \term -> void $ write d "remove_term" (back term)
        owedToState `shouldReturn` []
        tax 0.2
        owedAmounts `shouldReturn` [n 54]
        -- a term already taken back is not found
        for_ mistaken $ \term -> refused d "remove_term" (back term) `shouldReturn` Just "not found"
        -- the rate becomes 10 % on 1 April: the term of 20 % is ended on 31 March, and March keeps its 54 €
        current <- termsOf law
        for_ current $ \term -> do
            refused d "end_term" (back term <> ["ended" =: "1969-12-31"]) `shouldReturn` Just "invalid input"
            void $ write d "end_term" (back term <> ["ended" =: "2026-03-31"])
        tax' 0.1 "2026-04-01"
        owedAmounts `shouldReturn` [n 54]
        -- a sale of April is taxed at 10 %, by the new term alone
        sold "Sale of April" "2026-04-10"
        owedAmounts >>= (`shouldMatchList` [n 54, n 27])
        -- the end is taken back and said again: without it both terms would tax April
        for_ current $ \term -> void $ write d "end_term" (back term)
        owedAmounts >>= (`shouldMatchList` [n 54, n 27, n 54])
        for_ current $ \term -> void $ write d "end_term" (back term <> ["ended" =: "2026-03-31"])
        -- once the workshop has paid the State for March, the term of 20 % stays: the payment is taken back first
        march <- filter ((== n 54) . snd) <$> owedToState
        case march of
            [(commitment, _)] -> do
                -- the event gives no quantity: it pays what is left on the tax, 54 €
                payment <- new d "record_event" ["type" .= paid, "provider" .= workshop, "receiver" .= france, "resource" .= euro, "on" =: "2026-04-20", "fulfils" .= [object ["commitment" .= commitment]]]
                for_ current $ \term -> refused d "remove_term" (back term) `shouldReturn` Just "unprocessable"
                -- nor does the whole law leave, nor the term end before the sale
                refused d "remove_item" ["kind" =: "contract_type", "id" .= law] `shouldReturn` Just "unprocessable"
                for_ current $ \term -> refused d "end_term" (back term <> ["ended" =: "2026-02-28"]) `shouldReturn` Just "unprocessable"
                -- a term corrected in its place keeps what it created: the tax falls due another day, and stays paid
                let again more = ["contract_type" .= law, "type" .= taxOwed, "provider" .= the "provider", "receiver" .= named france, "ratio" .= n 0.2, "round_to" .= n 0.01, "base" =: "before_additions", "ended" =: "2026-03-31"] <> more
                    marchRow = (\answer -> [(at ["due"] row, at ["settled"] row) | row <- rowsAt ["rows"] answer, at ["commitment"] row == commitment]) <$> ask d "schedule" ["agent" .= workshop]
                marchRow `shouldReturn` [("2026-03-31", n 54)]
                -- the schedule asked for that commitment alone gives its row
                (map (at ["settled"]) . rowsAt ["rows"] <$> ask d "schedule" ["commitment" .= commitment]) `shouldReturn` [n 54]
                refused d "schedule" ["commitment" .= payment] `shouldReturn` Just "not found"
                listed <- termsOf law
                for_ current $ \term -> do
                    void $ write d "add_created_commitment" (again ["replaces" .= term, "on" .= fires "fulfilled" sale, "due" .= [endOfMonth, object ["step" =: "add_days", "count" .= n 20]]])
                    -- said again so that it would no longer fire on the sale, it is refused
                    refused d "add_created_commitment" (again ["replaces" .= term, "on" .= fires "fulfilled" paid, "due" .= [endOfMonth]]) `shouldReturn` Just "unprocessable"
                marchRow `shouldReturn` [("2026-04-20", n 54)]
                for_ current $ \term -> do
                    -- nor is it said again as owed to another agent, or by an operation that adds another kind of term
                    refused d "add_created_commitment" (filter ((/= "receiver") . fst) (again ["replaces" .= term, "on" .= fires "fulfilled" sale, "due" .= [endOfMonth]]) <> ["receiver" .= named joinery]) `shouldReturn` Just "unprocessable"
                    refused d "add_price_addition" ["contract_type" .= law, "replaces" .= term, "on" .= fires "fulfilled" sale, "ratio" .= n 0.2, "round_to" .= n 0.01] `shouldReturn` Just "invalid input"
                termsOf law `shouldReturn` listed
                refused d "add_created_commitment" (again ["replaces" .= law, "on" .= fires "fulfilled" sale, "due" .= [endOfMonth]]) `shouldReturn` Just "not found"
                void $ write d "unassign_event" ["event" .= payment, "commitment" .= commitment]
                for_ current $ \term -> void $ write d "remove_term" (back term)
                owedAmounts `shouldReturn` [n 27]
            _ -> expectationFailure "the workshop owes the State one commitment of 54 €"

    it "is a tax entered in one gesture, its three terms corrected together, and a price paid whole by an event with no quantity" $ do
        d <- desk
        [company, stateType] <- for ["Company", "State"] $ \name -> new d "add_type" ["kind" =: "agent_type", "name" =: name]
        workshop <- new d "add_item" ["kind" =: "agent", "name" =: "The Shared Bench", "type" .= company]
        joinery <- new d "add_item" ["kind" =: "agent", "name" =: "Menuiserie du Port", "type" .= company]
        france <- new d "add_item" ["kind" =: "agent", "name" =: "French State", "type" .= stateType]
        [euro, board] <- for ["Euro", "Oak board"] $ \name -> new d "add_type" ["kind" =: "resource_type", "name" =: name]
        sale <- new d "add_event_type" ["name" =: "Taxed sale", "hands_over" =: "rights"]
        [order, owed, taxOwed] <- for ["Order of goods", "Money owed", "Tax owed"] $ \name -> new d "add_commitment_type" ["name" =: name]
        plain <- new d "add_contract_type" ["name" =: "No particular terms", "reach" =: "own_contracts"]
        vat <- new d "add_contract_type" ["name" =: "Value added tax", "reach" =: "every_exchange"]
        let invoiced more = more <> ["contract_type" .= vat, "on" .= fires "fulfilled" sale, "state" .= france, "type" .= taxOwed, "round_to" .= n 0.01, "due" .= [endOfMonth]]
            termsOf kind = (\answer -> [at ["uuid"] term | item <- rowsAt ["items"] answer, at ["id"] item == toJSON kind, term <- rowsAt ["terms"] item]) <$> ask d "list_items" ["kind" =: "contract_type"]
            rowsOf agent = rowsAt ["rows"] <$> ask d "schedule" ["agent" .= agent]
            taxesOf agent = (\rows -> sort [at ["amount"] row | row <- rows, at ["why"] row == "created_by_term"]) <$> rowsOf agent
            priceOf agent = (\rows -> [at ["amount"] row | row <- rows, at ["receiver", "id"] row == toJSON workshop, at ["why"] row /= "created_by_term"]) <$> rowsOf agent
        void $ write d "add_tax" (invoiced ["rate" .= n 0.1])
        three <- termsOf vat
        length three `shouldBe` 3
        contract <- new d "add_item" ["kind" =: "contract", "name" =: "Sale of March", "type" .= plain]
        news d "agree_exchange" ["contract" .= contract, "agreed" =: "2026-03-14", "given" .= promise order (workshop, joinery) board 10 "2026-03-14", "in_return" .= promise owed (joinery, workshop) euro 270 "2026-03-14"] >>= \case
            [given, _] -> void $ new d "record_event" ["type" .= sale, "provider" .= workshop, "receiver" .= joinery, "resource" .= board, "quantity" .= n 10, "on" =: "2026-03-14", "fulfils" .= [object ["commitment" .= given]]]
            _ -> fail "an exchange is two commitments"
        -- at 10 %: the buyer owes 297, the seller owes the State 27 and the State owes the buyer 27
        priceOf joinery `shouldReturn` [n 297]
        taxesOf workshop `shouldReturn` [n 27]
        taxesOf joinery `shouldReturn` [n 27]
        -- corrected to 20 % by the identifier of the first term: the three follow, and keep their identifiers
        for_ (take 1 three) $ \whole -> void $ write d "add_tax" (invoiced ["rate" .= n 0.2, "replaces" .= whole])
        termsOf vat `shouldReturn` three
        priceOf joinery `shouldReturn` [n 324]
        taxesOf workshop `shouldReturn` [n 54]
        taxesOf joinery `shouldReturn` [n 54]
        -- another of its terms does not name the tax
        for_ (drop 1 three) $ \part -> refused d "add_tax" (invoiced ["rate" .= n 0.2, "replaces" .= part]) `shouldReturn` Just "not found"
        -- nor is one of the three said again alone, which would leave the price and the tax at two rates
        for_ (take 1 three) $ \whole -> refused d "add_price_addition" ["contract_type" .= vat, "replaces" .= whole, "on" .= fires "fulfilled" sale, "ratio" .= n 0.1, "round_to" .= n 0.01] `shouldReturn` Just "invalid input"
        -- ended by any of its terms, the tax ends whole: the sale of March is after its last day, and owes none
        for_ (drop 2 three) $ \part -> void $ write d "end_term" ["contract_type" .= vat, "term" .= part, "ended" =: "2026-02-28"]
        priceOf joinery `shouldReturn` [n 270]
        taxesOf workshop `shouldReturn` []
        termsOf vat `shouldReturn` three
        -- and taken back by any of them, it leaves whole
        for_ (take 1 (drop 1 three)) $ \part -> void $ write d "remove_term" ["contract_type" .= vat, "term" .= part]
        termsOf vat `shouldReturn` []
        -- an event with no quantity pays what is left: the joinery pays its 270 € whole, and nothing is left to pay twice
        let owedBy agent to = (\rows -> [at ["commitment"] row | row <- rows, at ["provider", "id"] row == toJSON agent, at ["receiver", "id"] row == toJSON to]) <$> rowsOf agent
            whole kind agent to = (\commitments -> ["type" .= kind, "provider" .= agent, "receiver" .= to, "resource" .= euro, "on" =: "2026-03-31", "fulfils" .= [object ["commitment" .= c] | c <- commitments]]) <$> owedBy agent to
        paid <- new d "add_event_type" ["name" =: "Payment", "hands_over" =: "rights"]
        void $ whole paid joinery workshop >>= new d "record_event"
        ((\rows -> [(at ["settled"] row, at ["left"] row) | row <- rows, at ["receiver", "id"] row == toJSON workshop]) <$> rowsOf joinery) `shouldReturn` [(n 270, n 0)]
        (whole paid joinery workshop >>= refused d "record_event") `shouldReturn` Just "unprocessable"
        refused d "record_event" ["type" .= paid, "provider" .= joinery, "receiver" .= workshop, "resource" .= euro, "on" =: "2026-03-31"] `shouldReturn` Just "invalid input"
        -- nor does it name a commitment twice, which would move twice what is left
        (owedBy joinery workshop >>= \cs -> refused d "record_event" ["type" .= paid, "provider" .= joinery, "receiver" .= workshop, "resource" .= euro, "on" =: "2026-03-31", "fulfils" .= [object ["commitment" .= c] | c <- cs <> cs]]) `shouldReturn` Just "invalid input"
