{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The case of the members' association (@docs/cases/members-association.md@),
entered through the operations as a client would, from an empty journal: the
views then give the figures of the case.
-}
module MembersSpec (spec) where

import Control.Monad (void)
import Data.Aeson (Value (Null, String), object, toJSON, (.=))
import Data.Aeson.Types (Pair)
import Data.Foldable (for_, traverse_)
import Data.Scientific (Scientific)
import Data.Text (Text)
import Data.Traversable (for)
import Data.UUID (UUID)
import Desk
import Test.Hspec

-- | What the story leaves to ask the views about.
data Told = Told
    { jardiniers :: UUID
    , fees :: [UUID]
    -- ^ The fees of Ada, Blaise and Chloé, in that order.
    , blaisePaid :: UUID
    , blaiseFee :: UUID
    , fullTime :: UUID
    , person :: UUID
    , promisedTo :: UUID -> UUID -> Value
    -- ^ A membership promised to that agent with no quantity, by a commitment type.
    , unsaid :: UUID -> Value
    -- ^ A membership promised to Ada with no quantity, by a commitment type.
    , owed :: UUID
    -- ^ A commitment type that computes no quantity.
    , blaise :: UUID
    , step7 :: UUID
    , chloe :: UUID
    , step4 :: UUID
    , newStep :: [Pair]
    -- ^ A step the case does not have: step 9.
    , rules :: UUID
    -- ^ The contract type of the memberships.
    , owing :: UUID -> Value
    -- ^ Euros Blaise promises the association with no quantity, by a commitment type.
    , paying :: Scientific -> [Pair]
    -- ^ Blaise pays that many euros on 1 February.
    , tooMuch :: [Pair]
    -- ^ Chloé pays 150 €, all of it said to answer her fee of 120 €.
    , toNoPerson :: [Pair]
    -- ^ A membership granted to the association itself.
    , nextYear :: [Pair]
    -- ^ The membership of 2027 promised to Ada on 5 January 2027, in return for the fee.
    }

-- | A factor read on the group of a type the provider of a commitment is in.
ofProvider :: Text -> UUID -> Value
ofProvider figure groupType = object ["from" =: "figure", "figure" =: figure, "of" =: "provider", "group_type" .= groupType]

-- | The case, entered in the order it is told.
story :: Desk -> IO Told
story d = do
    -- who
    association <- new d "add_type" ["kind" =: "agent_type", "name" =: "Association"]
    person <- new d "add_type" ["kind" =: "agent_type", "name" =: "Person"]
    jardiniers <- new d "add_item" ["kind" =: "agent", "name" =: "Les Jardiniers du Canal", "type" .= association]
    members <- for ["Ada", "Blaise", "Chloé"] $ \name -> new d "add_item" ["kind" =: "agent", "name" =: name, "type" .= person]
    -- what is counted
    euro <- new d "add_type" ["kind" =: "resource_type", "name" =: "Euro"]
    membership <- new d "add_type" ["kind" =: "resource_type", "name" =: "Membership 2026"]
    -- what the association knows about each member
    step <- new d "add_group_type" ["name" =: "Step", "one_per_item" .= True]
    employment <- new d "add_group_type" ["name" =: "Employment type", "one_per_item" .= True]
    let group :: UUID -> Text -> Text -> Scientific -> IO UUID
        group kind name figure value = do
            u <- new d "add_group" ["name" =: name, "type" .= kind, "holds" =: "agent", "of_type" .= person]
            u <$ write d "set_figure" ["on" .= u, "name" =: figure, "value" .= n value]
    step7 <- group step "Step 7" "Index" 600
    step4 <- group step "Step 4" "Index" 450
    fullTime <- group employment "Full time" "Rate" 0.4
    partTime <- group employment "Part time" "Rate" 0.2
    for_ (zip members [[step7, fullTime], [step4, fullTime], [step7, partTime]]) $ \(who, groups) ->
        for_ groups $ \into -> write d "put_in_group" ["item" .= who, "group" .= into]
    -- what can happen and be promised
    granted <- new d "add_event_type" ["name" =: "Membership granted", "hands_over" =: "rights", "receivers" .= person]
    payment <- new d "add_event_type" ["name" =: "Payment", "hands_over" =: "rights"]
    owed <- new d "add_commitment_type" ["name" =: "Membership owed", "receivers" .= person]
    fee <- new d "add_commitment_type" ["name" =: "Fee", "providers" .= person, "quantity" .= [ofProvider "Index" step, ofProvider "Rate" employment]]
    rules <- new d "add_contract_type" ["name" =: "Rules of the association", "reach" =: "own_contracts"]
    -- the year: a membership for each, in return for the fee its type computes
    fees <- for members $ \who -> do
        contract <- new d "add_item" ["kind" =: "contract", "name" =: "Membership 2026", "type" .= rules]
        news d "agree_exchange" ["contract" .= contract, "agreed" =: "2026-01-05", "given" .= promise owed (jardiniers, who) membership 1 "2026-01-05", "in_return" .= object ["type" .= fee, "provider" .= who, "receiver" .= jardiniers, "resource" .= euro, "due" =: "2026-03-31"]] >>= \case
            [given, back] -> back <$ pay d granted (jardiniers, who) membership 1 "2026-01-05" given 1
            _ -> fail "an exchange is two commitments"
    case zip members fees of
        [(ada, adaFee), (blaise, blaiseFee), (chloe, chloeFee)] -> do
            let event kind (provider, receiver) resource quantity = ["type" .= kind, "provider" .= provider, "receiver" .= receiver, "resource" .= resource, "quantity" .= n quantity, "on" =: "2026-02-01"]
                tooMuch = event payment (chloe, jardiniers) euro 150 <> ["fulfils" .= [object ["commitment" .= chloeFee, "quantity" .= n 150]]]
                toNoPerson = event granted (jardiniers, jardiniers) membership 1
                newStep = ["name" =: "Step 9", "type" .= step, "holds" =: "agent", "of_type" .= person]
                nextYear =
                    [ "agreed" =: "2027-01-05"
                    , "given" .= promise owed (jardiniers, ada) membership 1 "2027-01-05"
                    , "in_return" .= object ["type" .= fee, "provider" .= ada, "receiver" .= jardiniers, "resource" .= euro, "due" =: "2027-03-31"]
                    ]
            void $ pay d payment (ada, jardiniers) euro 100 "2026-01-15" adaFee 100
            void $ pay d payment (ada, jardiniers) euro 140 "2026-03-10" adaFee 140
            -- Blaise pays 200 €, said to fulfil his fee for all that fits: 180 € are all his fee can take
            blaisePaid <- new d "record_event" ["type" .= payment, "provider" .= blaise, "receiver" .= jardiniers, "resource" .= euro, "quantity" .= n 200, "on" =: "2026-01-20", "fulfils" .= [object ["commitment" .= blaiseFee]]]
            let promisedTo receiver kind = object ["type" .= kind, "provider" .= jardiniers, "receiver" .= receiver, "resource" .= membership, "due" =: "2026-01-05"]
            pure Told{owing = \kind -> object ["type" .= kind, "provider" .= blaise, "receiver" .= jardiniers, "resource" .= euro, "due" =: "2026-03-31"], paying = event payment (blaise, jardiniers) euro, person, promisedTo, jardiniers, fees, blaisePaid, blaiseFee, fullTime, owed, blaise, step7, chloe, step4, newStep, rules, tooMuch, toNoPerson, nextYear, unsaid = promisedTo ada}
        _ -> fail "the case has three members"

-- | One more contract under the rules of the association.
oneMore :: Desk -> Told -> IO UUID
oneMore d told = new d "add_item" ["kind" =: "contract", "name" =: "One more", "type" .= told.rules]

-- | Record an event that fulfils one commitment for a part of what it moves.
pay :: Desk -> UUID -> (UUID, UUID) -> UUID -> Scientific -> Text -> UUID -> Scientific -> IO UUID
pay d kind (provider, receiver) resource quantity on commitment part =
    new d "record_event" ["type" .= kind, "provider" .= provider, "receiver" .= receiver, "resource" .= resource, "quantity" .= n quantity, "on" =: on, "fulfils" .= [object ["commitment" .= commitment, "quantity" .= n part]]]

-- | The fee, what is paid towards it and what is left to pay, for each member in turn.
followed :: Desk -> Told -> [Pair] -> IO [(Value, Value, Value)]
followed d told more = for told.fees $ \owed -> do
    answer <- ask d "follow_up" (["commitment" .= owed] <> more)
    pure (at ["promised"] answer, at ["fulfilled"] answer, at ["left_to_fulfil"] answer)

spec :: Spec
spec = beforeAll (desk >>= \d -> (,) d <$> story d) . describe "the members' association, entered through the operations" $ do
    it "computes each fee from the step and the employment type of the member" $ \(d, told) ->
        map (\(fee, _, _) -> fee) <$> followed d told [] `shouldReturn` [n 240, n 180, n 120]

    it "knows on 31 January that Ada paid 100 € of her 240 €" $ \(d, told) ->
        take 1 <$> followed d told ["as_of" =: "2026-01-31"] `shouldReturn` [(n 240, n 100, n 140)]

    it "knows on 31 March what each paid towards the fee and what is left to pay" $ \(d, told) ->
        followed d told ["as_of" =: "2026-03-31"] `shouldReturn` [(n 240, n 240, n 0), (n 180, n 180, n 0), (n 120, n 0, n 120)]

    it "shows the association its fees in its own words, and each line opens the membership it comes from" $ \(d, told) -> do
        void . write d "add_table" $
            ["name" =: "Adhésion", "follow_ups" .= object ["contract_at_reading" .= True, "columns" .= [headed "resource_type" "Quoi", headed "promised" "Promis", headed "left_to_fulfil" "Reste"]]]
        membership <- tableNamed d "Adhésion"
        void . write d "add_table" $
            [ "name" =: "Cotisations"
            , "schedule"
                .= object
                    [ "way" =: "receives"
                    , "columns" .= [headed "partner" "Membre", headed "amount" "Cotisation", headed "settled" "Payé", headed "remaining" "Reste dû"]
                    , "opens" .= membership
                    ]
            ]
        fees <- tableNamed d "Cotisations"
        let figures answer = [(at ["item", "name"] who, map (at ["amount"]) amounts) | group <- rowsAt ["groups"] answer, row <- rowsAt ["rows"] group, who : amounts <- [rowsAt ["cells"] row]]
        answer <- ask d "read_table" ["table" .= fees, "agent" .= told.jardiniers]
        figures answer `shouldMatchList` [("Ada", [n 240, n 240, n 0]), ("Blaise", [n 180, n 180, n 0]), ("Chloé", [n 120, n 0, n 120])]
        [map (at ["amount"]) (rowsAt [] totals) | group <- rowsAt ["groups"] answer, totals <- rowsAt ["totals"] group] `shouldBe` [[], [n 540], [n 420], [n 120]]
        -- the line of Chloé opens her membership: the membership she was granted, and the fee she has yet to pay
        opened <- case [at ["opens"] row | group <- rowsAt ["groups"] answer, row <- rowsAt ["rows"] group, who : _ <- [rowsAt ["cells"] row], at ["item", "name"] who == "Chloé"] of
            [link] -> ask d "read_table" ["table" .= at ["table"] link, "agent" .= told.jardiniers, "with" .= at ["with"] link]
            links -> fail ("expected one line for Chloé, found " <> show (length links))
        [(at ["item", "name"] what, at ["amount"] promised, at ["amount"] left) | group <- rowsAt ["groups"] opened, row <- rowsAt ["rows"] group, [what, promised, left] <- [rowsAt ["cells"] row]]
            `shouldMatchList` [("Membership 2026", n 1, n 0), ("Euro", n 120, n 120)]
        -- the same table read for Chloé is hers: what she receives is the membership the association granted her
        hers <- ask d "read_table" ["table" .= fees, "agent" .= told.chloe]
        figures hers `shouldBe` [("Les Jardiniers du Canal", [n 1, n 1, n 0])]

    it "gives in one statement, per member: the fee, what is paid towards it, what is left and what is paid in excess" $ \(d, told) -> do
        answer <- ask d "statement" ["agent" .= told.jardiniers, "as_of" =: "2026-03-31"]
        [ (at ["partner", "name"] row, at ["promised"] row, at ["settled"] row, at ["left"] row, at ["unpromised"] row)
          | row <- rowsAt ["accounts"] answer
          , at ["way"] row == String "receives"
          ]
            `shouldMatchList` [(String "Ada", n 240, n 240, n 0, n 0), (String "Blaise", n 180, n 180, n 0, n 20), (String "Chloé", n 120, n 0, n 120, n 0)]
        rowsAt ["problems"] answer `shouldBe` []

    it "gives only who still owes and who paid too much when the statement is asked for what is open" $ \(d, told) -> do
        answer <- ask d "statement" ["agent" .= told.jardiniers, "as_of" =: "2026-03-31", "open_only" .= True]
        [(at ["partner", "name"] row, at ["way"] row, at ["left"] row, at ["unpromised"] row) | row <- rowsAt ["accounts"] answer]
            `shouldMatchList` [(String "Blaise", String "receives", n 0, n 20), (String "Chloé", String "receives", n 120, n 0)]

    it "shows the association who still owes and who paid too much, in its own words" $ \(d, told) -> do
        void . write d "add_table" $
            [ "name" =: "Soldes des membres"
            , "statement"
                .= object
                    [ "way" =: "receives"
                    , "open_only" .= True
                    , "columns" .= [headed "partner" "Membre", headed "promised" "Cotisation", headed "settled" "Payé", headed "remaining" "Reste dû", headed "unpromised" "Payé en trop"]
                    ]
            ]
        balances <- tableNamed d "Soldes des membres"
        answer <- ask d "read_table" ["table" .= balances, "agent" .= told.jardiniers, "as_of" =: "2026-03-31"]
        [(at ["item", "name"] who, map (at ["amount"]) amounts) | group <- rowsAt ["groups"] answer, row <- rowsAt ["rows"] group, who : amounts <- [rowsAt ["cells"] row]]
            `shouldMatchList` [("Blaise", [n 180, n 180, n 0, n 20]), ("Chloé", [n 120, n 0, n 120, n 0])]
        [map (at ["amount"]) (rowsAt [] totals) | group <- rowsAt ["groups"] answer, totals <- rowsAt ["totals"] group] `shouldBe` [[], [n 300], [n 180], [n 120], [n 20]]
        [at ["opens"] row | group <- rowsAt ["groups"] answer, row <- rowsAt ["rows"] group] `shouldSatisfy` all (== Null)
        refused d "read_table" ["table" .= balances, "agent" .= told.jardiniers, "with" .= told.blaise] `shouldReturn` Just "invalid input"
        refused d "add_table" ["name" =: "Rien", "statement" .= object ["columns" .= [headed "partner" "Membre"]], "schedule" .= object ["columns" .= [headed "due" "Échéance"]]] `shouldReturn` Just "invalid input"

    it "tells the 20 € Blaise paid in excess" $ \(d, told) -> do
        answer <- ask d "event_follow_up" ["event" .= told.blaisePaid]
        (at ["moved"] answer, at ["assigned"] answer, at ["unassigned"] answer) `shouldBe` (n 200, n 180, n 20)

    it "refuses a promise with no quantity when its type computes none" $ \(d, told) -> do
        contract <- oneMore d told
        refused d "agree_exchange" ["contract" .= contract, "agreed" =: "2026-01-05", "given" .= told.unsaid told.owed, "in_return" .= told.unsaid told.owed]
            `shouldReturn` Just "unprocessable"

    it "takes a rule that is the number 1 for a rule, not for the lack of one" $ \(d, told) -> do
        gift <- new d "add_commitment_type" ["name" =: "One of it", "quantity" .= [object ["from" =: "number", "number" .= n 1]]]
        contract <- oneMore d told
        promised <- news d "agree_exchange" ["contract" .= contract, "agreed" =: "2026-01-05", "given" .= told.unsaid gift, "in_return" .= told.unsaid gift]
        for promised (\c -> at ["promised"] <$> ask d "follow_up" ["commitment" .= c]) `shouldReturn` [n 1, n 1]

    it "names the contract of each row of the schedule, and lists those of one contract alone" $ \(d, told) -> do
        contract <- oneMore d told
        promised <- news d "agree_exchange" (["contract" .= contract] <> told.nextYear)
        rows <- rowsAt ["rows"] <$> ask d "schedule" ["contract" .= contract]
        map (at ["commitment"]) rows `shouldMatchList` map toJSON promised
        map (at ["contract", "name"]) rows `shouldBe` ["One more", "One more"]
        refused d "schedule" ["contract" .= told.blaise] `shouldReturn` Just "not found"

    it "rounds a computed quantity to the step its type names" $ \(d, told) -> do
        let half = object ["from" =: "number", "number" .= n 202.5]
        toTheEuro <- new d "add_commitment_type" ["name" =: "Fee in whole euros", "quantity" .= [half], "round_to" .= n 1]
        contract <- oneMore d told
        promised <- news d "agree_exchange" ["contract" .= contract, "agreed" =: "2026-01-05", "given" .= told.unsaid toTheEuro, "in_return" .= told.unsaid toTheEuro]
        for promised (\c -> at ["promised"] <$> ask d "follow_up" ["commitment" .= c]) `shouldReturn` [n 203, n 203]

    it "rounds a computed quantity to a step that is a figure: fees to the cent, then in whole euros from 2028, under one type" $ \(d, told) -> do
        let half = object ["from" =: "number", "number" .= n 202.5]
            step = object ["from" =: "own_figure", "figure" =: "Fee step", "of" =: "provider"]
        void $ write d "set_figure" ["on" .= told.jardiniers, "name" =: "Fee step", "value" .= n 0.01]
        void $ write d "set_figure" ["on" .= told.jardiniers, "name" =: "Fee step", "value" .= n 1, "since" =: "2028-01-01"]
        dated <- new d "add_commitment_type" ["name" =: "Fee to the step of its year", "quantity" .= [half], "round_to_figure" .= step]
        let agreedOn day = do
                contract <- oneMore d told
                promised <- news d "agree_exchange" ["contract" .= contract, "agreed" =: day, "given" .= told.unsaid dated, "in_return" .= told.unsaid dated]
                for promised (\c -> at ["promised"] <$> ask d "follow_up" ["commitment" .= c])
        traverse agreedOn ["2027-01-05", "2028-01-05"] `shouldReturn` [[n 202.5, n 202.5], [n 203, n 203]]
        -- one step or the other, and a way only with a step
        refused d "add_commitment_type" ["name" =: "Two steps", "quantity" .= [half], "round_to" .= n 1, "round_to_figure" .= step] `shouldReturn` Just "invalid input"
        refused d "add_commitment_type" ["name" =: "A way to nothing", "quantity" .= [half], "rounding" =: "up"] `shouldReturn` Just "invalid input"
        refused d "add_commitment_type" ["name" =: "A number for a figure", "quantity" .= [half], "round_to_figure" .= half] `shouldReturn` Just "invalid input"

    it "says a commitment type again in its place: the promises written before keep their rule, those written after follow the new one" $ \(d, told) -> do
        let rule more = ["name" =: "Fee said twice", "quantity" .= [object ["from" =: "number", "number" .= n 202.5]]] <> more
            agreedFor kind = do
                contract <- oneMore d told
                promised <- news d "agree_exchange" ["contract" .= contract, "agreed" =: "2026-01-05", "given" .= told.unsaid kind, "in_return" .= told.unsaid kind]
                pure (for promised (\c -> at ["promised"] <$> ask d "follow_up" ["commitment" .= c]))
        kind <- new d "add_commitment_type" (rule ["receivers" .= told.person])
        let shown part = (\listed -> [at ["rule", part] item | item <- rowsAt ["items"] listed, at ["id"] item == toJSON kind]) <$> ask d "list_items" ["kind" =: "commitment_type"]
        receivers <- shown "receivers"
        unrounded <- shown "qty"
        earlier <- agreedFor kind
        earlier `shouldReturn` [n 202.5, n 202.5]
        -- said again without who may receive: the type keeps them, and list_items shows the new rule
        new d "add_commitment_type" (rule ["replaces" .= kind, "round_to" .= n 1]) `shouldReturn` kind
        shown "receivers" `shouldReturn` receivers
        shown "qty" `shouldNotReturn` unrounded
        length receivers `shouldBe` 1
        later <- agreedFor kind
        later `shouldReturn` [n 203, n 203]
        earlier `shouldReturn` [n 202.5, n 202.5]
        refused d "add_commitment_type" (rule ["replaces" .= told.blaise]) `shouldReturn` Just "not found"
        refused d "add_commitment_type" (rule ["replaces" .= kind, "parent" .= kind]) `shouldReturn` Just "invalid input"

    it "computes a quantity from a figure of the member itself, the one that holds on the day agreed" $ \(d, told) -> do
        -- a member the case does not have: a pensioner, whose fee is a share of the pension
        dora <- new d "add_item" ["kind" =: "agent", "name" =: "Dora", "type" .= told.person]
        void $ write d "set_figure" ["on" .= dora, "name" =: "Pension", "value" .= n 1830.5]
        void $ write d "set_figure" ["on" .= dora, "name" =: "Pension", "value" .= n 2000, "since" =: "2027-01-01"]
        let pension extra = object (["from" =: "own_figure", "figure" =: "Pension", "of" =: "receiver"] <> extra)
        share <- new d "add_commitment_type" ["name" =: "Share of a pension", "quantity" .= [pension [], object ["from" =: "number", "number" .= n 0.01]], "round_to" .= n 1, "rounding" =: "up"]
        refused d "add_commitment_type" ["name" =: "Of a group too", "quantity" .= [pension ["group_type" .= told.rules]]] `shouldReturn` Just "invalid input"
        let agreedOn day = do
                contract <- oneMore d told
                promised <- news d "agree_exchange" ["contract" .= contract, "agreed" =: day, "given" .= told.promisedTo dora share, "in_return" .= told.promisedTo dora share]
                for promised (\c -> at ["promised"] <$> ask d "follow_up" ["commitment" .= c])
        traverse agreedOn ["2026-01-05", "2027-01-05"] `shouldReturn` [[n 19, n 19], [n 20, n 20]]

    it "rounds a computed quantity up or down when its type says so" $ \(d, told) -> do
        let fee way = do
                kind <- new d "add_commitment_type" ["name" =: ("Fee rounded " <> way), "quantity" .= [object ["from" =: "number", "number" .= n 202.25]], "round_to" .= n 1, "rounding" =: way]
                contract <- oneMore d told
                promised <- news d "agree_exchange" ["contract" .= contract, "agreed" =: "2026-01-05", "given" .= told.unsaid kind, "in_return" .= told.unsaid kind]
                for promised (\c -> at ["promised"] <$> ask d "follow_up" ["commitment" .= c])
        traverse fee ["up", "down", "nearest"] `shouldReturn` [[n 203, n 203], [n 202, n 202], [n 202, n 202]]

    it "refuses to round to a step that is not above zero, or to round a quantity no rule computes" $ \(d, _) -> do
        refused d "add_commitment_type" ["name" =: "To nothing", "quantity" .= [object ["from" =: "number", "number" .= n 1]], "round_to" .= n 0] `shouldReturn` Just "unprocessable"
        refused d "add_commitment_type" ["name" =: "No step", "quantity" .= [object ["from" =: "number", "number" .= n 1]], "rounding" =: "up"] `shouldReturn` Just "invalid input"
        refused d "add_commitment_type" ["name" =: "No rule", "rounding" =: "up"] `shouldReturn` Just "invalid input"
        refused d "add_commitment_type" ["name" =: "Of nothing", "round_to" .= n 1] `shouldReturn` Just "invalid input"

    it "refuses a payment assigned to a fee for more than what is left to pay on it, and writes nothing of it" $ \(d, told) -> do
        let events = length . rowsAt ["items"] <$> ask d "list_items" ["kind" =: "event"]
        already <- events
        refused d "record_event" told.tooMuch `shouldReturn` Just "unprocessable"
        events `shouldReturn` already

    it "refuses a membership granted to an agent who is not a person" $ \(d, told) ->
        refused d "record_event" told.toNoPerson `shouldReturn` Just "unprocessable"

    it "has received 440 €" $ \(d, told) -> do
        answer <- ask d "stock" ["agent" .= told.jardiniers, "as_of" =: "2026-03-31"]
        [at ["owns"] row | row <- rowsAt ["rows"] answer, at ["resource_type", "name"] row == "Euro"] `shouldBe` [n 440]

    it "received 300 € in January and 140 € in March, and handed over three memberships" $ \(d, told) -> do
        let moved from through = (\answer -> [(at ["resource_type", "name"] row, at ["received"] row, at ["provided"] row) | row <- rowsAt ["rows"] answer]) <$> ask d "movements" ["agent" .= told.jardiniers, "from" =: from, "through" =: through]
        -- the rows come in the order of identifiers, which each run draws anew
        moved "2026-01-01" "2026-01-31" >>= (`shouldMatchList` [("Euro", n 300, n 0), ("Membership 2026", n 0, n 3)])
        moved "2026-03-01" "2026-03-31" `shouldReturn` [("Euro", n 140, n 0)]
        moved "2026-02-01" "2026-02-28" `shouldReturn` []
        refused d "movements" ["agent" .= told.jardiniers, "from" =: "2026-03-31", "through" =: "2026-03-01"] `shouldReturn` Just "invalid input"

    it "shows the association its receipts in its own words: tables of what it received this month and this year" $ \(d, told) -> do
        let receipts name since = ["name" =: name, "movements" .= object ["since" =: since, "columns" .= [headed "resource_type" "Quoi", headed "received" "Reçu", headed "provided" "Remis"]]]
            rows answer = [(at ["item", "name"] what, at ["amount"] received, at ["amount"] provided) | group <- rowsAt ["groups"] answer, row <- rowsAt ["rows"] group, [what, received, provided] <- [rowsAt ["cells"] row]]
            readOn table day = rows <$> ask d "read_table" ["table" .= table, "agent" .= told.jardiniers, "as_of" =: day]
        void (write d "add_table" (receipts "Recettes du mois" "start_of_month"))
        void (write d "add_table" (receipts "Recettes de l'année" "start_of_year"))
        month <- tableNamed d "Recettes du mois"
        year <- tableNamed d "Recettes de l'année"
        readOn month "2026-03-31" `shouldReturn` [("Euro", n 140, n 0)]
        readOn month "2026-02-28" `shouldReturn` []
        readOn month "2026-01-31" >>= (`shouldMatchList` [("Euro", n 300, n 0), ("Membership 2026", n 0, n 3)])
        readOn year "2026-03-31" >>= (`shouldMatchList` [("Euro", n 440, n 0), ("Membership 2026", n 0, n 3)])
        -- the year starts again on the first of January
        readOn year "2027-01-15" `shouldReturn` []
        refused d "add_table" ["name" =: "Rien", "movements" .= object ["since" =: "start_of_week", "columns" .= [headed "received" "Reçu"]]] `shouldReturn` Just "invalid input"
        refused d "add_table" ["name" =: "Rien", "movements" .= object ["since" =: "start_of_year", "columns" .= ([] :: [Value])]] `shouldReturn` Just "invalid input"
        traverse_ (\table -> write d "remove_table" ["table" .= table]) [month, year]

    it "keeps the fees of 2026 when the rate of full time is 0.5 from 1 January 2027, and makes Ada's fee of 2027 300 €" $ \(d, told) -> do
        void $ write d "set_figure" ["on" .= told.fullTime, "name" =: "Rate", "value" .= n 0.5, "since" =: "2027-01-01"]
        map (\(fee, _, _) -> fee) <$> followed d told [] `shouldReturn` [n 240, n 180, n 120]
        contract <- oneMore d told
        promised <- news d "agree_exchange" (["contract" .= contract] <> told.nextYear)
        for (drop 1 promised) (\c -> at ["promised"] <$> ask d "follow_up" ["commitment" .= c]) `shouldReturn` [n 300]

    it "follows the rate of full time for those who have it, with nothing else to touch" $ \(d, told) -> do
        -- the case names no other rate for full time: 0.5 is chosen here, last, so that no other example sees it
        void $ write d "set_figure" ["on" .= told.fullTime, "name" =: "Rate", "value" .= n 0.5]
        map (\(fee, _, _) -> fee) <$> followed d told [] `shouldReturn` [n 300, n 225, n 120]

    it "moves a member to another step, since a member is on one step only" $ \(d, told) -> do
        moved <- write d "put_in_group" ["item" .= told.blaise, "group" .= told.step7]
        map (at ["what"] . toJSON) moved `shouldBe` ["Ungrouped", "Grouped"]
        map (\(fee, _, _) -> fee) <$> followed d told [] `shouldReturn` [n 300, n 300, n 120]

    it "refuses to take a member out of a group it is not in" $ \(d, told) ->
        refused d "take_out_of_group" ["item" .= told.jardiniers, "group" .= told.step7] `shouldReturn` Just "unprocessable"

    it "keeps Chloé's fee of 2026 when she moves to step 4 on 1 March 2027" $ \(d, told) -> do
        moved <- write d "put_in_group" ["item" .= told.chloe, "group" .= told.step4, "since" =: "2027-03-01"]
        map (at ["what"] . toJSON) moved `shouldBe` ["Ungrouped", "Grouped"]
        chloeFee d told `shouldReturn` [n 120]

    it "refuses to take her out of step 4 from the beginning, where she is from 1 March 2027 only" $ \(d, told) -> do
        refused d "take_out_of_group" ["item" .= told.chloe, "group" .= told.step4] `shouldReturn` Just "unprocessable"
        refused d "take_out_of_group" ["item" .= told.chloe, "group" .= told.step4, "since" =: "2027-02-28"] `shouldReturn` Just "unprocessable"

    it "ends a step corrected from the beginning where her later move begins, so that she is on one step each day" $ \(d, told) -> do
        step9 <- new d "add_group" told.newStep
        void $ write d "set_figure" ["on" .= step9, "name" =: "Index", "value" .= n 700]
        corrected <- write d "put_in_group" ["item" .= told.chloe, "group" .= step9]
        map (at ["what"] . toJSON) corrected `shouldBe` ["Ungrouped", "Grouped", "Ungrouped"]
        -- the index 700 of step 9 times the rate 0.2 of part time
        chloeFee d told `shouldReturn` [n 140]

    it "assigns to Blaise's fee, now 300 €, the 20 € of his payment that fulfilled nothing" $ \(d, told) -> do
        let whole part = ["event" .= told.blaisePaid, "fulfils" .= [object ["commitment" .= told.blaiseFee, "quantity" .= n part]]]
        -- the fee cannot be fulfilled beyond its 300 €
        refused d "assign_event" (whole 320) `shouldReturn` Just "unprocessable"
        -- 200 € takes the place of the 180 € said when the payment was recorded
        void $ write d "assign_event" (whole 200)
        blaise d told `shouldReturn` (n 300, n 200, n 100)
        paid <- ask d "event_follow_up" ["event" .= told.blaisePaid]
        (at ["moved"] paid, at ["assigned"] paid, at ["unassigned"] paid) `shouldBe` (n 200, n 200, n 0)

    it "takes back what a payment fulfils, and refuses when it fulfils nothing of that fee" $ \(d, told) -> do
        let pair = ["event" .= told.blaisePaid, "commitment" .= told.blaiseFee]
        void $ write d "unassign_event" pair
        blaise d told `shouldReturn` (n 300, n 0, n 300)
        refused d "unassign_event" pair `shouldReturn` Just "not found"
        refused d "assign_event" ["event" .= told.blaiseFee, "fulfils" .= ([] :: [Value])] `shouldReturn` Just "not found"

    it "refuses to assign a payment to nothing, or for nothing" $ \(d, told) -> do
        refused d "assign_event" ["event" .= told.blaisePaid, "fulfils" .= ([] :: [Value])] `shouldReturn` Just "invalid input"
        refused d "assign_event" ["event" .= told.blaisePaid, "fulfils" .= [object ["commitment" .= told.blaiseFee, "quantity" .= n 0]]] `shouldReturn` Just "invalid input"

    it "numbers the members as they are admitted, each number following the one before, and an item keeps its number" $ \(d, told) -> do
        void $ write d "add_numbering" ["name" =: "Member number", "kind" =: "agent", "of_type" .= told.person, "prefix" =: "M-", "digits" .= (4 :: Int)]
        let admit who = write d "number_item" ["item" .= who, "numbering" =: "Member number"]
            numberOf who = fmap (map (at ["numbers"]) . filter ((== toJSON who) . at ["id"]) . rowsAt ["items"]) (ask d "list_items" ["kind" =: "agent"])
            said number = [toJSON [object ["numbering" =: "Member number", "number" =: number]]]
        void $ admit told.chloe
        void $ admit told.blaise
        third <- new d "add_item" ["kind" =: "agent", "name" =: "Edmée", "type" .= told.person]
        void $ admit third
        numberOf told.chloe `shouldReturn` said "M-0001"
        numberOf told.blaise `shouldReturn` said "M-0002"
        numberOf third `shouldReturn` said "M-0003"
        -- the association is an agent too, but not a person: the numbering of the members does not number it
        refused d "number_item" ["item" .= told.jardiniers, "numbering" =: "Member number"] `shouldReturn` Just "unprocessable"
        refused d "add_numbering" ["name" =: " ", "kind" =: "agent"] `shouldReturn` Just "invalid input"
        -- the type named must be a type of the kind numbered: a group type would number no agent
        refused d "add_numbering" ["name" =: "Card number", "kind" =: "agent", "of_type" .= told.rules] `shouldReturn` Just "not found"
        refused d "number_item" ["item" .= told.blaise, "numbering" =: "Member number"] `shouldReturn` Just "unprocessable"
        refused d "number_item" ["item" .= told.blaise, "numbering" =: "Invoice number"] `shouldReturn` Just "not found"
        refused d "add_numbering" ["name" =: "Member number", "kind" =: "group"] `shouldReturn` Just "unprocessable"

    it "assigns a payment for all that fits when no quantity is said: all of it, then what is left of the fee, then nothing" $ \(d, told) -> do
        let fitting event = ["event" .= event, "fulfils" .= [object ["commitment" .= told.blaiseFee]]]
        -- the 200 € of the payment fit in the fee of 300 €, and saying it again changes nothing
        void $ write d "assign_event" (fitting told.blaisePaid)
        void $ write d "assign_event" (fitting told.blaisePaid)
        blaise d told `shouldReturn` (n 300, n 200, n 100)
        -- of 150 € more, 100 € are all the fee can still take
        second <- new d "record_event" (told.paying 150 <> ["fulfils" .= [object ["commitment" .= told.blaiseFee]]])
        blaise d told `shouldReturn` (n 300, n 300, n 0)
        paid <- ask d "event_follow_up" ["event" .= second]
        (at ["moved"] paid, at ["assigned"] paid, at ["unassigned"] paid) `shouldBe` (n 150, n 100, n 50)
        -- a quantity said for another commitment is taken off first, wherever it stands in the list
        gift <- new d "add_commitment_type" ["name" =: "Gift", "quantity" .= [object ["from" =: "number", "number" .= n 40]]]
        contract <- oneMore d told
        promised <- news d "agree_exchange" ["contract" .= contract, "agreed" =: "2026-01-05", "given" .= told.unsaid gift, "in_return" .= told.owing gift]
        void $ write d "unassign_event" ["event" .= second, "commitment" .= told.blaiseFee]
        third <- new d "record_event" (told.paying 110 <> ["fulfils" .= ([object ["commitment" .= told.blaiseFee]] <> [object ["commitment" .= c, "quantity" .= n 30] | c <- drop 1 promised])])
        split <- ask d "event_follow_up" ["event" .= third]
        (at ["moved"] split, at ["assigned"] split, at ["unassigned"] split) `shouldBe` (n 110, n 110, n 0)
        blaise d told `shouldReturn` (n 300, n 280, n 20)
        void $ write d "assign_event" (fitting second)
        -- the fee is settled: nothing of another payment fits any more
        refused d "record_event" (told.paying 10 <> ["fulfils" .= [object ["commitment" .= told.blaiseFee]]]) `shouldReturn` Just "unprocessable"
  where
    blaise d told = (\answer -> (at ["promised"] answer, at ["fulfilled"] answer, at ["left_to_fulfil"] answer)) <$> ask d "follow_up" ["commitment" .= told.blaiseFee]
    chloeFee d told = for (drop 2 told.fees) (\c -> at ["promised"] <$> ask d "follow_up" ["commitment" .= c])
