{-# LANGUAGE OverloadedStrings #-}

{- | A business buys an article only from a supplier it approved for it. An
approval is a group that holds the supplier and the article, from a day:
a view lists what was received and no approval covers, and refuses nothing.
-}
module UnlistedSpec (spec) where

import Control.Monad (void)
import Data.Aeson (toJSON, (.=))
import Data.Traversable (for)
import Desk
import Payload (Payload (AddedResource))
import Resource.Resource (Resource (..))
import Test.Hspec
import Typed.Type qualified as TType

spec :: Spec
spec = describe "what an agent received from a provider no group lists for it" $ do
    it "lists a purchase no approval covers on its day, and nothing an approval names by its lot's type" $ do
        d <- desk
        company <- new d "add_type" ["kind" =: "agent_type", "name" =: "Company"]
        [soleil, ratna, kesar, opening, givre] <- for ["Soleil Import", "Ratna Orchards", "Kesar Farms", "Opening stock", "Glaces Givre"] $ \name -> new d "add_item" ["kind" =: "agent", "name" =: name, "type" .= company]
        goods <- new d "add_type" ["kind" =: "resource_type", "name" =: "Goods"]
        [mango, guava, lychee] <- for ["kg of mango purée", "kg of guava purée", "kg of lychee purée"] $ \name -> new d "add_type" ["kind" =: "resource_type", "name" =: name, "parent" .= goods]
        euro <- new d "add_type" ["kind" =: "resource_type", "name" =: "EUR"]
        handed <- new d "add_event_type" ["name" =: "Delivery", "hands_over" =: "rights"]
        approval <- new d "add_group_type" ["name" =: "Approval", "one_per_item" .= False]
        let approve name items = do
                group <- new d "add_group" ["name" =: name, "type" .= approval]
                group <$ for items (\item -> write d "put_in_group" ["item" .= item, "group" .= group])
            lot name kind = new d "add_resource" ["name" =: name, "type" .= kind, "quantity" .= n 1000]
            moved parties what on = void $ new d "record_event" ["type" .= handed, "provider" .= fst parties, "receiver" .= snd parties, "resource" .= what, "quantity" .= n 1000, "on" =: on]
            notCovered more = (\answer -> [(at ["on"] row, at ["provider", "name"] row, at ["resource_type", "name"] row) | row <- rowsAt ["rows"] answer]) <$> ask d "unlisted" (["agent" .= soleil, "listed_by" .= approval] <> more)
        void $ approve "Ratna for mango" [ratna, mango]
        kesarForGuava <- approve "Kesar for guava" [kesar, guava]
        -- what was there at the start needs no approval: its agent is named with the type above every good
        void $ approve "What was there at the start" [opening, goods]
        [m1, g1, g2, g3, l1, o1] <- for [("M-01", mango), ("G-01", guava), ("G-02", guava), ("G-03", guava), ("L-01", lychee), ("O-01", lychee)] (uncurry lot)
        -- the approval names the article, the delivery a lot of it
        moved (ratna, soleil) m1 "2026-03-01"
        -- Ratna is approved for mango, not for guava
        moved (ratna, soleil) g1 "2026-03-02"
        -- nobody is approved for lychee, which is in no group
        moved (ratna, soleil) l1 "2026-03-03"
        moved (opening, soleil) o1 "2026-01-01"
        -- Kesar is approved for guava until the end of May
        void $ write d "take_out_of_group" ["item" .= kesar, "group" .= kesarForGuava, "since" =: "2026-06-01"]
        moved (kesar, soleil) g2 "2026-05-20"
        moved (kesar, soleil) g3 "2026-07-10"
        -- what Soleil sells, and the money it receives, are not its purchases of goods
        moved (soleil, givre) m1 "2026-04-01"
        moved (givre, soleil) euro "2026-04-02"
        notCovered ["resource_type" .= goods]
            `shouldReturn` [("2026-03-02", "Ratna Orchards", "kg of guava purée"), ("2026-03-03", "Ratna Orchards", "kg of lychee purée"), ("2026-07-10", "Kesar Farms", "kg of guava purée")]
        -- one delivery accepted on its own: the approval names the lot
        void $ approve "Lychee of March, accepted" [ratna, l1]
        length <$> notCovered ["resource_type" .= goods] `shouldReturn` 2
        -- a lot entered again under another type is still read under the type its delivery moved it under
        void $ write d "write_facts" ["facts" .= [toJSON (AddedResource (Resource TType.Resource m1 lychee 1000))]]
        length <$> notCovered ["resource_type" .= goods] `shouldReturn` 2
        -- without the resource type, the money received from a customer no approval names is listed too
        length <$> notCovered [] `shouldReturn` 3
