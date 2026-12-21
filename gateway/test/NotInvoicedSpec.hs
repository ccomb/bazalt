{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

{- | What is due and not invoiced yet, when an invoice is a document that
holds the delivery it was read from and no term says when the price is due.
-}
module NotInvoicedSpec (spec) where

import Control.Monad (void)
import Data.Aeson (object, toJSON, (.=))
import Data.List (sort)
import Data.Traversable (for)
import Desk
import Test.Hspec

spec :: Spec
spec = describe "what is due and that no invoice asks for yet" $ do
    it "leaves out a price whose delivery is held by an invoice, and keeps the one whose delivery is only on a delivery note" $ do
        d <- desk
        company <- new d "add_type" ["kind" =: "agent_type", "name" =: "Company"]
        [workshop, joinery] <- for ["The Shared Bench", "Menuiserie du Port"] $ \name -> new d "add_item" ["kind" =: "agent", "name" =: name, "type" .= company]
        [euro, board] <- for ["Euro", "Oak board"] $ \name -> new d "add_type" ["kind" =: "resource_type", "name" =: name]
        sale <- new d "add_event_type" ["name" =: "Delivery", "hands_over" =: "rights"]
        [order, owed] <- for ["Order of goods", "Money owed"] $ \name -> new d "add_commitment_type" ["name" =: name]
        plain <- new d "add_contract_type" ["name" =: "No particular terms", "reach" =: "own_contracts"]
        contract <- new d "add_item" ["kind" =: "contract", "name" =: "Sales over the counter", "type" .= plain]
        document <- new d "add_group_type" ["name" =: "Document", "one_per_item" .= False]
        [invoice, note] <- for ["Invoice", "Delivery note"] $ \name -> new d "add_group_type" ["name" =: name, "one_per_item" .= False, "parent" .= document]
        let sold quantity price on =
                news d "agree_exchange" ["contract" .= contract, "agreed" =: on, "given" .= promise order (workshop, joinery) board quantity on, "in_return" .= promise owed (joinery, workshop) euro price on] >>= \case
                    [given, _] -> new d "record_event" ["type" .= sale, "provider" .= workshop, "receiver" .= joinery, "resource" .= board, "quantity" .= n quantity, "on" =: on, "fulfils" .= [object ["commitment" .= given]]]
                    _ -> fail "an exchange is two commitments"
            readFrom kind name delivery = do
                group <- new d "add_group" ["name" =: name, "type" .= kind, "holds" =: "event"]
                void $ write d "put_in_group" ["item" .= delivery, "group" .= group]
            notIn kind = (\answer -> sort [at ["amount"] row | row <- rowsAt ["rows"] answer]) <$> ask d "schedule" ["agent" .= workshop, "outside" .= kind]
        march <- sold 10 270 "2026-03-14"
        april <- sold 4 108 "2026-04-02"
        notIn invoice `shouldReturn` [n 4, n 10, n 108, n 270]
        -- the invoice of March is read, and April has its delivery note only: its four boards and their 108 € are still to invoice
        readFrom invoice "Invoice 2026-031" march
        readFrom note "Delivery note of 2 April" april
        notIn invoice `shouldReturn` [n 4, n 108]
        -- every document counts for the type above them
        notIn document `shouldReturn` []

    it "keeps the instalment of a delivery that is not invoiced when another delivery of the same order is" $ do
        d <- desk
        company <- new d "add_type" ["kind" =: "agent_type", "name" =: "Company"]
        [workshop, joinery] <- for ["The Shared Bench", "Menuiserie du Port"] $ \name -> new d "add_item" ["kind" =: "agent", "name" =: name, "type" .= company]
        [euro, board] <- for ["Euro", "Oak board"] $ \name -> new d "add_type" ["kind" =: "resource_type", "name" =: name]
        sale <- new d "add_event_type" ["name" =: "Delivery", "hands_over" =: "rights"]
        [order, owed] <- for ["Order of goods", "Money owed"] $ \name -> new d "add_commitment_type" ["name" =: name]
        terms <- new d "add_contract_type" ["name" =: "30 days after delivery", "reach" =: "own_contracts"]
        void $ write d "add_payment_term" ["contract_type" .= terms, "on" .= fires "fulfilled" sale, "ratio" .= n 1, "round_to" .= n 0.01, "base" =: "before_additions", "due" .= [addDays 30]]
        contract <- new d "add_item" ["kind" =: "contract", "name" =: "Order of March", "type" .= terms]
        invoice <- new d "add_group_type" ["name" =: "Invoice", "one_per_item" .= False]
        boards <-
            news d "agree_exchange" ["contract" .= contract, "agreed" =: "2026-03-02", "given" .= promise order (workshop, joinery) board 10 "2026-04-02", "in_return" .= promise owed (joinery, workshop) euro 270 "2026-05-02"] >>= \case
                [given, _] -> pure given
                _ -> fail "an exchange is two commitments"
        let delivered quantity on = new d "record_event" ["type" .= sale, "provider" .= workshop, "receiver" .= joinery, "resource" .= board, "quantity" .= n quantity, "on" =: on, "fulfils" .= [object ["commitment" .= boards, "quantity" .= n quantity]]]
            owedOutside = (\answer -> sort [at ["amount"] row | row <- rowsAt ["rows"] answer, at ["resource_type", "id"] row == toJSON euro]) <$> ask d "schedule" ["agent" .= workshop, "outside" .= invoice]
        march <- delivered 6 "2026-03-14"
        void $ delivered 4 "2026-04-02"
        owedOutside `shouldReturn` [n 108, n 162]
        -- six boards are invoiced: the 108 € of the four others are still to invoice
        group <- new d "add_group" ["name" =: "Invoice 2026-031", "type" .= invoice, "holds" =: "event"]
        void $ write d "put_in_group" ["item" .= march, "group" .= group]
        owedOutside `shouldReturn` [n 108]
