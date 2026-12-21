{-# LANGUAGE OverloadedStrings #-}

-- | What set_figure gave an item is read back, each figure with the day it holds from.
module FiguresSpec (spec) where

import Control.Monad (void)
import Data.Aeson (Value (Null), (.=))
import Desk
import Test.Hspec

spec :: Spec
spec = describe "the figures of an item" $ do
    it "are read with the day each holds from, a row per day it was set from" $ do
        d <- desk
        kilo <- new d "add_type" ["kind" =: "resource_type", "name" =: "kg of mango purée"]
        lot <- new d "add_resource" ["name" =: "A-01", "type" .= kilo, "quantity" .= n 1000]
        let set name value since = void $ write d "set_figure" (["on" .= lot, "name" =: name, "value" .= n value] <> since)
        set "Pallets counted" 12 []
        set "Pallets counted" 10 ["since" =: "2026-05-01"]
        -- a figure says a day: the lot is to be sold before 1 March 2027
        set "Past its best-before day" 1 ["since" =: "2027-03-01"]
        answer <- ask d "figures" ["item" .= lot]
        [(at ["name"] row, at ["value"] row, at ["since"] row) | row <- rowsAt ["rows"] answer]
            `shouldBe` [("Pallets counted", n 12, Null), ("Pallets counted", n 10, "2026-05-01"), ("Past its best-before day", n 1, "2027-03-01")]
