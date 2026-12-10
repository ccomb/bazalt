module Tests exposing (days, fulfilments, numbersShown, refusals, rounding)

import Day
import Dict
import Expect
import Expression.Rational as R
import Expression.Unary as U
import Ontology.Expression.Unary exposing (Operator(..), Way(..))
import Ontology.Hierarchy.Type as HType
import Ontology.MessageFlow exposing (MessageFlow(..))
import Ontology.Payload as Payload
import Ontology.Service exposing (Service(..))
import Prng.Uuid as Uuid
import Random.Pcg.Extended as Random
import State
import Test exposing (Test, describe, test)
import Time


{-| What an event fulfils is kept as the engine keeps it: one quantity per
event and commitment, corrected when said again, and gone with the event.
-}
fulfilments : Test
fulfilments =
    let
        ( uuids, _ ) =
            Random.step (Random.list 3 Uuid.generator) (Random.initialSeed 1 [ 2, 3 ])

        after message payloads =
            List.foldl (\load -> State.aggregate { meta = { uuid = message, when = Time.millisToPosix 0, from = [ Front ], flow = Processed, author = Nothing }, load = load }) State.empty payloads
                |> .fulfilments
                |> Dict.values
                |> List.map .qty
    in
    case uuids of
        [ message, event, commitment ] ->
            let
                fulfilled n =
                    Payload.Fulfilled { event = event, commitment = commitment, qty = { numerator = n, denominator = 1 } }
            in
            describe "what an event fulfils"
                [ test "is corrected when said again" <|
                    \_ -> Expect.equal (after message [ fulfilled 10, fulfilled 7 ]) [ { numerator = 7, denominator = 1 } ]
                , test "is taken back" <|
                    \_ -> Expect.equal (after message [ fulfilled 10, Payload.Unfulfilled { event = event, commitment = commitment, qty = { numerator = 10, denominator = 1 } } ]) []
                , test "leaves with the event" <|
                    \_ -> Expect.equal (after message [ fulfilled 10, Payload.RemovedEvent event ]) []
                , test "leaves with the commitment" <|
                    \_ -> Expect.equal (after message [ fulfilled 10, Payload.RemovedCommitment commitment ]) []
                ]

        _ ->
            test "three identifiers were asked for" <| \_ -> Expect.fail "not three"


{-| A day typed in the studio is the instant the gateway writes for that day:
the start of the day, whatever the place of the browser.
-}
days : Test
days =
    describe "a day typed as 2026-03-14"
        [ test "is the instant that day starts" <|
            \_ -> Expect.equal (Day.fromIso "2026-03-14" |> Result.map Time.posixToMillis) (Ok 1773446400000)
        , test "is shown again as it was typed" <|
            \_ -> Expect.equal (Day.fromIso "2024-02-29" |> Result.map Day.toIso) (Ok "2024-02-29")
        , test "is refused when it is not a day" <|
            \_ -> Expect.err (Day.fromIso "2026-02-30")
        , test "is refused in another form" <|
            \_ -> Expect.err (Day.fromIso "2026-W11-6")
        ]


{-| A number is shown as a decimal only when the decimal is the number.
-}
numbersShown : Test
numbersShown =
    describe "a number shown"
        [ test "23/25 is 0.92" <| \_ -> Expect.equal (R.display { numerator = 23, denominator = 25 }) "0.92"
        , test "a third stays a fraction" <| \_ -> Expect.equal (R.display { numerator = 1, denominator = 3 }) "1/3"
        , test "ten decimals stay a decimal" <| \_ -> Expect.equal (R.display { numerator = 10823456789, denominator = 10000000000 }) "1.0823456789"
        , test "a whole number has no point" <| \_ -> Expect.equal (R.display { numerator = 900, denominator = 1 }) "900"
        ]


{-| A fact the engine refused is not in the state the studio shows, in
whatever order the browser kept the request and its refusal, while a request
still waiting is shown as if accepted.
-}
refusals : Test
refusals =
    let
        ( uuids, _ ) =
            Random.step (Random.list 2 Uuid.generator) (Random.initialSeed 1 [ 2, 3 ])

        message flow ( uuid, type_ ) =
            { meta = { uuid = uuid, when = Time.millisToPosix 0, from = [ Front ], flow = flow, author = Nothing }
            , load = Payload.AddedResourceType { what = HType.ResourceType, uuid = type_, parent = Nothing }
            }

        shown messages =
            Dict.size (State.replay messages).resourceTypes
    in
    case uuids of
        [ a, b ] ->
            describe "a refused fact"
                [ test "is not shown" <|
                    \_ -> Expect.equal (shown [ message Requested ( a, b ), message (Error "no") ( a, b ) ]) 0
                , test "is not shown when its refusal is read first" <|
                    \_ -> Expect.equal (shown [ message (Error "no") ( a, b ), message Requested ( a, b ) ]) 0
                , test "leaves a waiting request shown" <|
                    \_ -> Expect.equal (shown [ message Requested ( a, b ), message Requested ( b, a ), message (Error "no") ( b, a ) ]) 1
                , test "is still said to be held when the studio connects" <|
                    \_ -> Expect.equal (Dict.size (State.replay [ message Requested ( a, b ), message (Error "no") ( a, b ) ]).uuids) 2
                , test "keeps its reason to show" <|
                    \_ -> Expect.equal (Dict.size (State.replay [ message Requested ( a, b ), message (Error "no") ( a, b ) ]).pendingMessages) 1
                ]

        _ ->
            test "two identifiers were asked for" <| \_ -> Expect.fail "not two"


{-| The studio computes what the engine computes: the cases to the nearest
down to "12 to 5", and those up and down, are those of the engine's tests
(`rea/test/EvalSpec.hs`). The others are the studio's own: a fraction written
with a negative lower part, a count of steps beyond 32 bits, and a quantity
that divides by zero, none of which the engine's numbers can hold or get
wrong.
-}
rounding : Test
rounding =
    let
        of_ n d =
            { numerator = n, denominator = d }

        to step quantity expected =
            test (R.toString quantity ++ " to " ++ R.toString step) <|
                \_ -> Expect.equal (R.roundTo Nearest step quantity) expected
    in
    describe "rounding to a step"
        [ to R.one (of_ 405 2) (Just (of_ 203 1))
        , to R.one (of_ 20249 100) (Just (of_ 202 1))
        , to R.one (of_ -405 2) (Just (of_ -203 1))
        , to R.one (of_ 405 -2) (Just (of_ -203 1))
        , to (of_ 1 100) (of_ 1 3) (Just (of_ 33 100))
        , to (of_ 5 1) (of_ 12 1) (Just (of_ 10 1))

        -- more steps than 32 bits count: (//) would wrap to a negative number
        , to (of_ 1 100) (of_ 25000000 1) (Just (of_ 2500000000 100))
        , to (of_ 0 1) (of_ 12 1) Nothing
        , to (of_ -1 1) (of_ 12 1) Nothing
        , test "up is the multiple above, down the one below" <|
            \_ ->
                Expect.equal
                    (List.map (\( way, q ) -> R.roundTo way R.one q) [ ( Up, of_ 20201 100 ), ( Up, of_ 202 1 ), ( Up, of_ -405 2 ), ( Down, of_ 20299 100 ), ( Down, of_ 202 1 ), ( Down, of_ -405 2 ) ])
                    (List.map (\n -> Just (of_ n 1)) [ 203, 202, -202, 202, 202, -203 ])
        , test "a third of a euro up to the cent" <|
            \_ -> Expect.equal (R.roundTo Up (of_ 1 100) (of_ 1 3)) (Just (of_ 34 100))
        , test "a quantity that divides by zero is not blamed on the step" <|
            \_ -> Expect.equal (U.eval (Round { step = R.one, way = Nearest }) (R.inv (of_ 0 1))) (Err "The expression divides by zero.")
        ]
