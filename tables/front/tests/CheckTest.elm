module CheckTest exposing (suite)

import Answer exposing (Answer(..), Given, Step(..))
import Check
import Entry exposing (Entries, Entry, What(..))
import Expect
import Html
import Html.Attributes as Attr
import Json.Encode as Encode
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import Time
import Words


type Msg
    = Doubt String
    | Keep
    | Give (List Given)
    | Ignore


{-| A contract and its invoice, which the payment of the invoice holds.
-}
entries : Entries
entries =
    { agent = named "importer", items = [ entry "contract" Agreed [], entry "invoice" (Promised moved) [ { what = Happened moved, type_ = named "payment" } ] ], leftOut = 0, problems = [] }


moved : Entry.Moves
moved =
    { provider = named "importer", receiver = named "carrier", lot = Nothing, unit = named "euro", quantity = Just 2000, day = "2026-04-24" }


named : String -> { id : String, name : String }
named name =
    { id = name, name = name }


entry : String -> What -> List Entry.Holder -> Entry
entry id what heldBy =
    { id = id, what = what, type_ = named id, contracts = [ named "Freight of March" ], counts = True, by = Nothing, at = Time.millisToPosix 0, heldBy = heldBy }


shown : Maybe Step -> Query.Single Msg
shown step =
    Check.view Words.english Time.utc (Maybe.map (\at -> { step = at, doubt = Doubt, keep = Keep, give = Give, ignore = Ignore }) step) entries
        |> Html.div []
        |> Query.fromHtml


button : String -> List Selector.Selector
button label =
    [ Selector.tag "button", Selector.attribute (Attr.attribute "aria-label" label) ]


click : Int -> ( String, Encode.Value )
click times =
    ( "click", Encode.object [ ( "detail", Encode.int times ) ] )


pressed : Step -> String -> ( String, Encode.Value ) -> Event.Event Msg
pressed step label event =
    shown (Just step) |> Query.find (button label) |> Event.simulate event


suite : Test
suite =
    describe "the buttons of what is to be checked"
        [ test "are not there for who cannot answer, who is not told what to refuse first either" <|
            \_ ->
                shown Nothing
                    |> Expect.all [ Query.findAll [ Selector.tag "button" ] >> Query.count (Expect.equal 0), Query.hasNot [ Selector.containing [ Selector.text "To refuse first" ] ] ]
        , test "give the yes of an item, and that of all a contract holds, the contract first" <|
            \_ ->
                [ ( "Approve, invoice due 2026-04-24, 2\u{202F}000 euro, Freight of March", [ ( Yes, "invoice" ) ] ), ( "Approve all, Freight of March", [ ( Yes, "contract" ), ( Yes, "invoice" ) ] ) ]
                    |> List.map (\( label, given ) () -> pressed Idle label (click 1) |> Event.expect (Give given))
                    |> (\checks -> Expect.all checks ())
        , test "ask for a no twice, and say that the no to a contract takes what it promises" <|
            \_ ->
                [ \() -> pressed Idle "Refuse, Contract contract, Freight of March" (click 1) |> Event.expect (Doubt "contract")
                , \() -> pressed (Doubting "contract") "Refuse with what it promises, Contract contract, Freight of March" (click 1) |> Event.expect (Give [ ( No, "contract" ) ])
                , \() -> pressed (Doubting "contract") "Keep, Contract contract, Freight of March" (click 1) |> Event.expect Keep
                ]
                    |> (\checks -> Expect.all checks ())
        , test "offer no no to what something holds, and say what to refuse first" <|
            \_ ->
                shown (Just Idle)
                    |> Expect.all [ Query.hasNot (button "Refuse, invoice due 2026-04-24, 2\u{202F}000 euro, Freight of March"), Query.has [ Selector.text "To refuse first: payment on 2026-04-24, 2\u{202F}000 euro" ] ]
        , test "do nothing at the second click of a double click, which falls on what took their place, and answer to the keyboard" <|
            \_ ->
                [ \() -> pressed Idle "Approve, invoice due 2026-04-24, 2\u{202F}000 euro, Freight of March" (click 2) |> Event.toResult |> Expect.err
                , \() -> pressed Idle "Approve, invoice due 2026-04-24, 2\u{202F}000 euro, Freight of March" (click 0) |> Event.expect (Give [ ( Yes, "invoice" ) ])
                ]
                    |> (\checks -> Expect.all checks ())
        , test "are pressed once by Enter held down, which would answer the next entry, and let the key held down that goes from one to the next" <|
            \_ ->
                let
                    press key held =
                        pressed Idle "Approve, invoice due 2026-04-24, 2\u{202F}000 euro, Freight of March" ( "keydown", Encode.object [ ( "key", Encode.string key ), ( "repeat", Encode.bool held ) ] )
                in
                [ \() -> press "Enter" True |> Event.expectPreventDefault
                , \() -> press "Enter" False |> Event.toResult |> Expect.err
                , \() -> press "Tab" True |> Event.toResult |> Expect.err
                ]
                    |> (\checks -> Expect.all checks ())
        , test "do nothing while an answer is on its way" <|
            \_ ->
                [ Giving ( Yes, "contract" ) [], Reading ]
                    |> List.map (\step () -> pressed step "Approve, invoice due 2026-04-24, 2\u{202F}000 euro, Freight of March" (click 1) |> Event.toResult |> Expect.err)
                    |> (\checks -> Expect.all checks ())
        ]
