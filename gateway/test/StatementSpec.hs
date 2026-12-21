{-# LANGUAGE OverloadedStrings #-}

{- | A week of storage split by the statement of the warehouse keeper, which
says what it invoices on and is not what the events say it holds.
-}
module StatementSpec (spec) where

import Control.Monad (void)
import Data.Aeson (toJSON, (.=))
import Data.List (sort)
import Data.Traversable (for)
import Desk
import Test.Hspec

spec :: Spec
spec = describe "a cost split by a figure of the lots" $ do
    it "follows the statement of each week, whatever the keeper holds by the events, and refuses a lot counted that no deal took" $ do
        d <- desk
        company <- new d "add_type" ["kind" =: "agent_type", "name" =: "Company"]
        [soleil, ratna, quai] <- for ["Soleil Import", "Ratna Orchards", "Entrepôts du Quai"] $ \name -> new d "add_item" ["kind" =: "agent", "name" =: name, "type" .= company]
        [kilo, storage] <- for ["kg of mango purée", "Week of storage"] $ \name -> new d "add_type" ["kind" =: "resource_type", "name" =: name]
        deal <- new d "add_type" ["kind" =: "process_type", "name" =: "Deal"]
        [d1, d2] <- for ["D1", "D2"] $ \name -> new d "add_item" ["kind" =: "process", "name" =: name, "type" .= deal]
        [bought, served] <- for ["Purchase", "Service received"] $ \name -> new d "add_event_type" ["name" =: name, "hands_over" =: "rights"]
        [lotA, lotB, stray] <- for ["A-01", "B-01", "C-01"] $ \name -> new d "add_resource" ["name" =: name, "type" .= kilo, "quantity" .= n 8000]
        -- each deal buys its lot; nothing says the keeper has them: the goods changed hands on paper only
        void $ new d "record_event" ["type" .= bought, "provider" .= ratna, "receiver" .= soleil, "resource" .= lotA, "quantity" .= n 8000, "on" =: "2026-04-20", "process" .= d1]
        void $ new d "record_event" ["type" .= bought, "provider" .= ratna, "receiver" .= soleil, "resource" .= lotB, "quantity" .= n 8000, "on" =: "2026-04-20", "process" .= d2]
        weeks <- for ["2026-05-04", "2026-05-11"] $ \on -> new d "record_event" ["type" .= served, "provider" .= quai, "receiver" .= soleil, "resource" .= storage, "quantity" .= n 1, "on" =: on]
        let counted lot kilos since = void $ write d "set_figure" ["on" .= lot, "name" =: "Counted by the keeper", "value" .= n kilos, "since" =: since]
            splitBy week on = (\facts -> sort [(at ["load", "process"] fact, (at ["load", "qty", "numerator"] fact, at ["load", "qty", "denominator"] fact)) | fact <- map toJSON facts]) <$> write d "allocate_cost" ["event" .= week, "figure" =: "Counted by the keeper", "counted_in" .= kilo, "round_up" .= False, "on" =: on]
            shares = sort . map (\(process, (top, bottom)) -> (toJSON process, (n top, n bottom)))
        -- the statement of 4 May counts 6,000 kg of A and 2,000 kg of B; that of 11 May, 2,000 kg of each
        counted lotA 6000 "2026-05-04"
        counted lotB 2000 "2026-05-04"
        counted lotA 2000 "2026-05-11"
        case weeks of
            [first, second] -> do
                splitBy first "2026-05-04" `shouldReturn` shares [(d1, (3, 4)), (d2, (1, 4))]
                -- a lot the statement counts and that no deal took would bear none of the week
                counted stray 500 "2026-05-11"
                refused d "allocate_cost" ["event" .= second, "figure" =: "Counted by the keeper", "counted_in" .= kilo, "round_up" .= False, "on" =: "2026-05-11"] `shouldReturn` Just "unprocessable"
                counted stray 0 "2026-05-11"
                splitBy second "2026-05-11" `shouldReturn` shares [(d1, (1, 2)), (d2, (1, 2))]
                -- a figure no lot carries, and a key said twice or not at all
                refused d "allocate_cost" ["event" .= second, "figure" =: "Counted by nobody", "counted_in" .= kilo, "round_up" .= False, "on" =: "2026-05-11"] `shouldReturn` Just "unprocessable"
                refused d "allocate_cost" ["event" .= second, "figure" =: "Counted by the keeper", "held_by" .= quai, "counted_in" .= kilo, "round_up" .= False, "on" =: "2026-05-11"] `shouldReturn` Just "invalid input"
                refused d "allocate_cost" ["event" .= second, "counted_in" .= kilo, "round_up" .= False, "on" =: "2026-05-11"] `shouldReturn` Just "invalid input"
            _ -> fail "two weeks were recorded"
