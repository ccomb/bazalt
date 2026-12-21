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
        -- a figure can be a day: the lot is best before 28 February 2027, first entered a month too early
        void $ write d "set_figure" ["on" .= lot, "name" =: "Best before", "day" =: "2027-01-31"]
        void $ write d "set_figure" ["on" .= lot, "name" =: "Best before", "day" =: "2027-02-28"]
        answer <- ask d "figures" ["item" .= lot]
        [(at ["name"] row, at ["value"] row, at ["day"] row, at ["since"] row) | row <- rowsAt ["rows"] answer]
            `shouldBe` [("Best before", Null, "2027-02-28", Null), ("Pallets counted", n 12, Null, Null), ("Pallets counted", n 10, Null, "2026-05-01")]
        -- the days left are counted from today to the day
        [at ["days_left"] row | row <- rowsAt ["rows"] answer, at ["name"] row == "Best before"] `shouldSatisfy` notElem Null
        -- a name that holds a number is not given a day, which would break what reads it, nor the reverse
        refused d "set_figure" ["on" .= lot, "name" =: "Pallets counted", "day" =: "2027-02-28"] >>= (`shouldSatisfy` (/= Nothing))
        refused d "set_figure" ["on" .= lot, "name" =: "Best before", "value" .= n 1] >>= (`shouldSatisfy` (/= Nothing))
        -- a figure is a number or a day, not both and not neither
        refused d "set_figure" ["on" .= lot, "name" =: "Best before", "day" =: "2027-02-28", "value" .= n 1] >>= (`shouldSatisfy` (/= Nothing))
        refused d "set_figure" ["on" .= lot, "name" =: "Best before"] >>= (`shouldSatisfy` (/= Nothing))
