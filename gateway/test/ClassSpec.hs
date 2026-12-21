{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The tax of a sale follows where the goods are kept and where the buyer
is (ADR 0037). The table is groups: a row holds the keepers, the buyers,
the article or the family, and the event type its sales are of. The
operation that records a sale reads the row and writes the event under it.
-}
module ClassSpec (spec) where

import Control.Monad (void)
import Data.Aeson (toJSON, (.=))
import Data.Aeson.Types (Pair)
import Data.Maybe (isJust)
import Data.Text (Text)
import Data.Traversable (for)
import Data.UUID (UUID)
import Desk
import Event.Event (Event (..))
import Payload (Payload (AddedEvent, AddedResource))
import Resource.Resource (Resource (..))
import Test.Hspec
import Typed.Type qualified as TType

spec :: Spec
spec = describe "the event type of a sale, read from a table of groups" $ do
    it "follows who kept the lot the day before, who buys it and what it is" $ do
        d <- desk
        company <- new d "add_type" ["kind" =: "agent_type", "name" =: "Company"]
        [soleil, nord, sur, givre, helado] <- for ["Soleil Import", "Entrepôt Nord", "Almacén Sur", "Glaces Givre", "Helados Sol"] $ \name -> new d "add_item" ["kind" =: "agent", "name" =: name, "type" .= company]
        goods <- new d "add_type" ["kind" =: "resource_type", "name" =: "Goods"]
        [mango, lychee] <- for ["kg of mango purée", "kg of lychee purée"] $ \name -> new d "add_type" ["kind" =: "resource_type", "name" =: name, "parent" .= goods]
        stored <- new d "add_event_type" ["name" =: "Put in a warehouse", "hands_over" =: "control"]
        sold <- new d "add_event_type" ["name" =: "Sale of goods", "hands_over" =: "rights"]
        [inFrance, abroad, fromSpain] <- for ["Sold in France, 5.5 %", "Sold from France to another country", "Bought in Spain by a French buyer"] $ \name -> new d "add_event_type" ["name" =: name, "parent" .= sold, "hands_over" =: "rights"]
        returned <- new d "add_event_type" ["name" =: "Goods returned", "parent" .= sold, "hands_over" =: "rights_back"]
        place <- new d "add_group_type" ["name" =: "Country", "one_per_item" .= False]
        table <- new d "add_group_type" ["name" =: "Tax of a sale", "one_per_item" .= False]
        let group kind name items = do
                g <- new d "add_group" ["name" =: name, "type" .= kind]
                g <$ for items (\item -> write d "put_in_group" ["item" .= item, "group" .= g])
        -- a country is one group for those who keep goods there and another for those who buy there
        [keptInFrance, keptInSpain] <- for [("Kept in France", [nord]), ("Kept in Spain", [sur])] (uncurry (group place))
        buyersInFrance <- group place "Buyers in France" [givre]
        buyersInSpain <- group place "Buyers in Spain" [helado]
        -- two mirrored rows: France to Spain is not Spain to France
        void $ group table "Goods, France to France" [keptInFrance, buyersInFrance, goods, inFrance]
        void $ group table "Goods, France to Spain" [keptInFrance, buyersInSpain, goods, abroad]
        void $ group table "Goods, Spain to France" [keptInSpain, buyersInFrance, goods, fromSpain]
        -- one article has its own row, which goes before the row of its family
        void $ group table "Lychee, France to France" [keptInFrance, buyersInFrance, lychee, abroad]
        let lot name kind = new d "add_resource" ["name" =: name, "type" .= kind, "quantity" .= n 1000]
            keptBy keeper what on = void $ new d "record_event" ["type" .= stored, "provider" .= soleil, "receiver" .= keeper, "resource" .= what, "quantity" .= n 1000, "on" =: on]
            sale :: UUID -> UUID -> Text -> [Pair]
            sale buyer what on = ["type" .= sold, "provider" .= soleil, "receiver" .= buyer, "resource" .= what, "quantity" .= n 100, "on" =: on]
            classed fields = do
                written <- write d "record_event" (fields <> ["class_from" .= table])
                pure [e.type_ | AddedEvent e <- written]
        [m1, m2, l1, m3] <- for [("M-01", mango), ("M-02", mango), ("L-01", lychee), ("M-03", mango)] (uncurry lot)
        keptBy nord m1 "2026-03-01"
        keptBy sur m2 "2026-03-01"
        keptBy nord l1 "2026-03-01"
        classed (sale givre m1 "2026-03-10") `shouldReturn` [inFrance]
        classed (sale helado m1 "2026-03-10") `shouldReturn` [abroad]
        classed (sale givre m2 "2026-03-10") `shouldReturn` [fromSpain]
        classed (sale givre l1 "2026-03-10") `shouldReturn` [abroad]
        -- a buyer that took delivery of a part of the lot is not where the rest is kept
        void $ new d "record_event" ["type" .= stored, "provider" .= nord, "receiver" .= helado, "resource" .= m1, "quantity" .= n 100, "on" =: "2026-03-10"]
        classed (sale givre m1 "2026-03-11") `shouldReturn` [inFrance]
        classed (sale helado m1 "2026-03-11") `shouldReturn` [abroad]
        -- a lot entered again under another type is still the lot the warehouse holds
        void $ write d "write_facts" ["facts" .= [toJSON (AddedResource (Resource TType.Resource l1 mango 1000))]]
        classed (sale givre l1 "2026-03-11") `shouldReturn` [inFrance]
        void $ write d "write_facts" ["facts" .= [toJSON (AddedResource (Resource TType.Resource l1 lychee 1000))]]
        -- without the table the event is of the type given, as before
        written <- write d "record_event" (sale givre m1 "2026-03-11")
        [e.type_ | AddedEvent e <- written] `shouldBe` [sold]
        -- the lot moves to Spain on 20 March: a sale of 15 March entered afterwards still reads France
        void $ new d "record_event" ["type" .= stored, "provider" .= nord, "receiver" .= sur, "resource" .= m1, "quantity" .= n 1000, "on" =: "2026-03-20"]
        classed (sale givre m1 "2026-03-15") `shouldReturn` [inFrance]
        classed (sale givre m1 "2026-03-25") `shouldReturn` [fromSpain]
        -- a lot that came in on the day of its sale was kept by nobody the day before: nothing is guessed
        keptBy nord m3 "2026-04-01"
        let notClassed fields = isJust <$> refused d "record_event" (fields <> ["class_from" .= table])
        notClassed (sale givre m3 "2026-04-01") `shouldReturn` True
        classed (sale givre m3 "2026-04-02") `shouldReturn` [inFrance]
        -- what names no lot is kept by nobody
        notClassed (sale givre mango "2026-04-02") `shouldReturn` True
        -- a return is the same exchange the other way round: its type is given
        notClassed ["type" .= returned, "provider" .= givre, "receiver" .= soleil, "resource" .= m3, "quantity" .= n 10, "on" =: "2026-04-05"] `shouldReturn` True
        -- a buyer that left the group is no longer named by its rows
        void $ write d "take_out_of_group" ["item" .= givre, "group" .= buyersInFrance, "since" =: "2026-06-01"]
        notClassed (sale givre m3 "2026-06-02") `shouldReturn` True
        classed (sale givre m3 "2026-05-31") `shouldReturn` [inFrance]
        -- two rows as close that disagree are no answer
        void $ group table "Goods, France to Spain, again" [keptInFrance, buyersInSpain, goods, inFrance]
        notClassed (sale helado l1 "2026-03-12") `shouldReturn` True
