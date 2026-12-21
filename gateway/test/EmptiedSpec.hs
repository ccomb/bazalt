{-# LANGUAGE OverloadedStrings #-}

{- | A lot sold out and a lot that never came in both leave nothing in stock:
the stock tells them apart when asked, and the movements say what came in
and what went out of each lot.
-}
module EmptiedSpec (spec) where

import Control.Monad (void)
import Data.Aeson (Value (Null), (.=))
import Data.List (sort)
import Data.Traversable (for)
import Desk
import Test.Hspec

spec :: Spec
spec = describe "a lot with nothing left" $ do
    it "keeps a row at zero when it was received and sold out, has none when it never came in, and says what came in and went out of each lot" $ do
        d <- desk
        company <- new d "add_type" ["kind" =: "agent_type", "name" =: "Company"]
        [soleil, ratna, givre] <- for ["Soleil Import", "Ratna Orchards", "Glaces Givre"] $ \name -> new d "add_item" ["kind" =: "agent", "name" =: name, "type" .= company]
        kilo <- new d "add_type" ["kind" =: "resource_type", "name" =: "kg of mango purée"]
        handed <- new d "add_event_type" ["name" =: "Delivery", "hands_over" =: "rights"]
        -- the third lot is ordered and has not come in
        [soldOut, half, _] <- for ["A-01", "B-01", "C-01"] $ \name -> new d "add_resource" ["name" =: name, "type" .= kilo, "quantity" .= n 1000]
        let moved parties lot quantity on = void $ new d "record_event" ["type" .= handed, "provider" .= fst parties, "receiver" .= snd parties, "resource" .= lot, "quantity" .= n quantity, "on" =: on]
            stockOf more = (\answer -> sort [(at ["resource", "name"] row, at ["owns"] row) | row <- rowsAt ["rows"] answer]) <$> ask d "stock" (["agent" .= soleil] <> more)
        moved (ratna, soleil) soldOut 1000 "2026-03-20"
        moved (ratna, soleil) half 1000 "2026-03-20"
        moved (soleil, givre) soldOut 1000 "2026-04-10"
        moved (soleil, givre) half 400 "2026-04-10"
        stockOf [] `shouldReturn` [("B-01", n 600)]
        stockOf ["emptied" .= True] `shouldReturn` [("A-01", n 0), ("B-01", n 600)]
        -- what came in and what went out of each lot, where the movements of the resource type add the lots up
        let passed more = (\answer -> sort [(at ["resource", "name"] row, at ["received"] row, at ["provided"] row) | row <- rowsAt ["rows"] answer]) <$> ask d "movements" (["agent" .= soleil, "from" =: "2026-01-01", "through" =: "2026-12-31"] <> more)
        passed [] `shouldReturn` [(Null, n 2000, n 1400)]
        passed ["by_lot" .= True] `shouldReturn` [("A-01", n 1000, n 1000), ("B-01", n 1000, n 400)]
