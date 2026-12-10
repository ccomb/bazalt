{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

{- | A tax the buyer recovers only when it is a company: a workshop sells
boards to a company and to a person, then credits the person for a part.
-}
module PrivateBuyerSpec (spec) where

import Agent.Agent (Agent (Agent))
import Control.Monad (void)
import Data.Aeson (Value, object, toJSON, (.=))
import Data.Scientific (Scientific)
import Data.Text (Text)
import Data.Traversable (for)
import Data.UUID (UUID)
import Desk
import Payload (Payload (AddedAgent))
import Test.Hspec
import Typed.Type qualified as TType

spec :: Spec
spec = describe "a tax a private person does not recover" $ do
    it "is owed by the State to a company that buys, not to a person, and a person credited owes nothing back" $ do
        d <- desk
        -- the seller has a type of its own: the law names who does not recover, so it need not list who does
        [cooperative, company, person, stateType] <- for ["Cooperative", "Company", "Person", "State"] $ \name -> new d "add_type" ["kind" =: "agent_type", "name" =: name]
        workshop <- new d "add_item" ["kind" =: "agent", "name" =: "The Shared Bench", "type" .= cooperative]
        joinery <- new d "add_item" ["kind" =: "agent", "name" =: "Menuiserie du Port", "type" .= company]
        ines <- new d "add_item" ["kind" =: "agent", "name" =: "Ines", "type" .= person]
        france <- new d "add_item" ["kind" =: "agent", "name" =: "French State", "type" .= stateType]
        [euro, board] <- for ["Euro", "Oak board"] $ \name -> new d "add_type" ["kind" =: "resource_type", "name" =: name]
        sale <- new d "add_event_type" ["name" =: "Taxed sale", "hands_over" =: "rights"]
        paid <- new d "add_event_type" ["name" =: "Payment", "hands_over" =: "rights"]
        credit <- new d "add_event_type" ["name" =: "Taxed sale credited", "parent" .= sale, "hands_over" =: "rights_back"]
        [order, owed, taxOwed] <- for ["Order of goods", "Money owed", "Tax owed"] $ \name -> new d "add_commitment_type" ["name" =: name]
        plain <- new d "add_contract_type" ["name" =: "No particular terms", "reach" =: "own_contracts"]
        law <- new d "add_contract_type" ["name" =: "Tax law", "reach" =: "every_exchange"]
        let cents = ["round_to" .= n 0.01]
            side provider receiver =
                void . write d "add_created_commitment" $
                    ["contract_type" .= law, "on" .= fires "fulfilled" sale, "type" .= taxOwed, "provider" .= provider, "receiver" .= receiver, "ratio" .= n 0.2, "base" =: "before_additions", "due" .= [endOfMonth], "not_for_type" .= person]
                        <> cents
        void $ write d "add_price_addition" (["contract_type" .= law, "on" .= fires "fulfilled" sale, "ratio" .= n 0.2] <> cents)
        side (the "provider") (named france)
        side (named france) (the "receiver")
        let deal :: Text -> UUID -> (UUID, UUID) -> Scientific -> Scientific -> Text -> IO ()
            deal name kind (provider, receiver) boards price on = do
                contract <- new d "add_item" ["kind" =: "contract", "name" =: name, "type" .= plain]
                news d "agree_exchange" ["contract" .= contract, "agreed" =: on, "given" .= promise order (provider, receiver) board boards on, "in_return" .= promise owed (receiver, provider) euro price on] >>= \case
                    [given, _] -> void $ new d "record_event" ["type" .= kind, "provider" .= provider, "receiver" .= receiver, "resource" .= board, "quantity" .= n boards, "on" =: on, "fulfils" .= [object ["commitment" .= given]]]
                    _ -> fail "an exchange is two commitments"
            towardsState agent = (\answer -> [(at ["month"] row, at ["owes"] row, at ["is_owed"] row) | row <- rowsAt ["rows"] answer]) <$> ask d "position" ["agent" .= agent, "towards" .= france]
            noTax = [] :: [(Value, Value, Value)]
        -- 10 boards for 270 € to each buyer, on 14 March: the workshop owes the tax of both sales
        deal "Sale to the joinery" sale (workshop, joinery) 10 270 "2026-03-14"
        deal "Sale to Ines" sale (workshop, ines) 10 270 "2026-03-14"
        towardsState workshop `shouldReturn` [("2026-03", n 108, n 0)]
        towardsState joinery `shouldReturn` [("2026-03", n 0, n 54)]
        towardsState ines `shouldReturn` noTax
        -- Ines hands 2 boards back on 2 April: the workshop takes its tax back, Ines owes the State nothing
        deal "Credit to Ines" credit (ines, workshop) 2 54 "2026-04-02"
        towardsState workshop `shouldReturn` [("2026-03", n 108, n 0), ("2026-04", n 0, n 10.80)]
        towardsState ines `shouldReturn` noTax
        -- the joinery hands 2 boards back too: it owes back the tax it had recovered
        deal "Credit to the joinery" credit (joinery, workshop) 2 54 "2026-04-02"
        towardsState joinery `shouldReturn` [("2026-03", n 0, n 54), ("2026-04", n 10.80, n 0)]
        -- a limit on a term whose two parties are named would change nothing
        refused d "add_created_commitment" ["contract_type" .= law, "on" .= fires "fulfilled" sale, "type" .= taxOwed, "provider" .= named france, "receiver" .= named workshop, "ratio" .= n 0.2, "round_to" .= n 0.01, "base" =: "before_additions", "due" .= [endOfMonth], "not_for_type" .= person]
            `shouldReturn` Just "invalid input"
        -- the State pays the joinery the 54 € of March: the joinery can no longer become a person, which would undo what was paid
        recovered <- (\answer -> [at ["commitment"] row | row <- rowsAt ["rows"] answer, at ["provider", "id"] row == toJSON france, at ["amount"] row == n 54]) <$> ask d "schedule" ["agent" .= joinery]
        case recovered of
            [commitment] -> void $ new d "record_event" ["type" .= paid, "provider" .= france, "receiver" .= joinery, "resource" .= euro, "quantity" .= n 54, "on" =: "2026-04-20", "fulfils" .= [object ["commitment" .= commitment]]]
            _ -> expectationFailure "the State owes the joinery one commitment of 54 €"
        let entered as = ["facts" .= [toJSON (AddedAgent (Agent TType.Agent joinery as))]]
        refused d "write_facts" (entered person) `shouldReturn` Just "unprocessable"
        void $ write d "write_facts" (entered cooperative)
