{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

{- | What a payment term fired by a delivery was to make due, before the
delivery and after it: a joinery pays 70 % of its order on delivery, and
sells its old pallets back under the same contract.
-}
module TermProgressSpec (spec) where

import Control.Monad (void)
import Data.Aeson (Value (Null), object, toJSON, (.=))
import Data.Traversable (for)
import Desk
import Test.Hspec

spec :: Spec
spec = describe "a payment term fired by a delivery" $ do
    it "plans its share of all the contract promises in the currency, rounded as it rounds, and says what it made of it" $ do
        d <- desk
        company <- new d "add_type" ["kind" =: "agent_type", "name" =: "Company"]
        [workshop, joinery] <- for ["The Shared Bench", "Menuiserie du Port"] $ \name -> new d "add_item" ["kind" =: "agent", "name" =: name, "type" .= company]
        [euro, board, pallet] <- for ["Euro", "Oak board", "Old pallet"] $ \name -> new d "add_type" ["kind" =: "resource_type", "name" =: name]
        sale <- new d "add_event_type" ["name" =: "Delivery", "hands_over" =: "rights"]
        [order, owed] <- for ["Order of goods", "Money owed"] $ \name -> new d "add_commitment_type" ["name" =: name]
        terms <- new d "add_contract_type" ["name" =: "70 % on delivery", "reach" =: "own_contracts"]
        void $ write d "add_payment_term" ["contract_type" .= terms, "on" .= fires "fulfilled" sale, "ratio" .= n 0.7, "round_to" .= n 0.01, "base" =: "before_additions", "due" .= [addDays 30]]
        contract <- new d "add_item" ["kind" =: "contract", "name" =: "Order of March", "type" .= terms]
        let agree given back = news d "agree_exchange" ["contract" .= contract, "agreed" =: "2026-03-02", "given" .= given, "in_return" .= back]
            progress = do
                answer <- ask d "term_progress" ["contract" .= contract, "resource_type" .= euro]
                pure ([(at ["planned"] row, at ["made"] row, at ["to_come"] row, at ["due"] row, at ["next_due"] row) | row <- rowsAt ["terms"] answer], at ["problems"] answer)
            nothing = toJSON ([] :: [Value])
        -- ten boards for 100.01 €, and the joinery's old pallets taken back for 10 € the workshop owes
        boards <-
            agree (promise order (workshop, joinery) board 10 "2026-03-20") (promise owed (joinery, workshop) euro 100.01 "2026-04-20") >>= \case
                [given, _] -> pure given
                _ -> fail "an exchange is two commitments"
        void $ agree (promise order (joinery, workshop) pallet 5 "2026-03-20") (promise owed (workshop, joinery) euro 10 "2026-04-20")
        -- before the delivery: 70 % of the 110.01 € promised in euros whoever owes them, to the cent, all of it to come
        progress `shouldReturn` ([(n 77.01, n 0, n 77.01, n 0, Null)], nothing)
        -- the boards are delivered: 70 % of their 100.01 € fall due 30 days later, and the share of the pallets stays to come
        void $ new d "record_event" ["type" .= sale, "provider" .= workshop, "receiver" .= joinery, "resource" .= board, "quantity" .= n 10, "on" =: "2026-03-20", "fulfils" .= [object ["commitment" .= boards]]]
        progress `shouldReturn` ([(n 77.01, n 70.01, n 7, n 70.01, "2026-04-19")], nothing)
