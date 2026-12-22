module ArrangeTest exposing (suite)

import Arrange exposing (Direction(..), asGiven)
import Expect
import Sheet exposing (Cell(..), Gathered, Row, Status(..))
import Test exposing (Test, describe, test)
import Words exposing (Words)


row : String -> Cell -> Row
row name cell =
    { cells = [ Names { id = name, name = name }, cell ], opens = Nothing }


euros : Float -> Cell
euros amount =
    Counts { amount = amount, unit = { id = "euro", name = "Euro" } }


groups : List Gathered
groups =
    [ { by = Just (Names { id = "f", name = "French State" }), rows = [ row "May" (euros 569.25), row "June" Blank, row "July" (euros 7.2) ], totals = [ [], [] ] }
    , { by = Just (Names { id = "q", name = "Entrepôts du Quai" }), rows = [ row "Storage of May" (euros 72) ], totals = [ [], [] ] }
    ]


names : List Gathered -> List (List String)
names =
    List.map (.rows >> List.map (.cells >> List.head >> Maybe.map (Words.cell Words.english) >> Maybe.withDefault ""))


arrange : Words -> Arrange.Arrangement -> List Gathered -> List Gathered
arrange words =
    Arrange.arrange (Words.cell words)


suite : Test
suite =
    describe "how its reader looks through a table"
        [ test "a table is shown as the gateway gave it until its reader asks for something" <|
            \_ -> arrange Words.english asGiven groups |> Expect.equal groups
        , test "the rows that hold what is searched are kept, whatever the case, and a group with none left is not shown" <|
            \_ ->
                [ "MAY", " 569.25 ", "storage" ]
                    |> List.map (\search -> arrange Words.english { asGiven | search = search } groups |> names)
                    |> Expect.equal [ [ [ "May" ], [ "Storage of May" ] ], [ [ "May" ] ], [ [ "Storage of May" ] ] ]
        , test "an amount is found as it is shown, its digits in threes and its decimals lined up" <|
            \_ ->
                [ "7.20", "21 600", "21\u{202F}600", "−21 600.00", "7.21" ]
                    |> List.map
                        (\search ->
                            arrange Words.english { asGiven | search = search } [ { by = Nothing, rows = [ row "July" (euros 7.2), row "August" (euros -21600) ], totals = [ [], [] ] } ]
                                |> names
                        )
                    |> Expect.equal [ [ [ "July" ] ], [ [ "August" ] ], [ [ "August" ] ], [ [ "August" ] ], [] ]
        , test "words that end with a figure are searched as they are written" <|
            \_ ->
                arrange Words.english { asGiven | search = "purée, 10" } [ { by = Nothing, rows = [ row "Purée, 10 kg" Blank, row "Purée, 15 kg" Blank ], totals = [ [], [] ] } ]
                    |> names
                    |> Expect.equal [ [ "Purée, 10 kg" ] ]
        , test "what waits for a yes is told by its status, not by a name that says the same word" <|
            \_ ->
                arrange Words.french { asGiven | waiting = True } [ { by = Nothing, rows = [ row "Devis proposé" (Stands Validated), row "Contrat de mai" (Stands Proposed) ], totals = [ [], [] ] } ]
                    |> names
                    |> Expect.equal [ [ "Contrat de mai" ] ]
        , test "a group searched by its name keeps all its rows" <|
            \_ -> arrange Words.english { asGiven | search = "french" } groups |> names |> Expect.equal [ [ "May", "June", "July" ] ]
        , test "an amount is found with a point or a comma, whatever the language" <|
            \_ ->
                [ ( Words.english, "569,25" ), ( Words.french, "569.25" ), ( Words.french, "569,25" ) ]
                    |> List.map (\( words, search ) -> arrange words { asGiven | search = search } groups |> names)
                    |> Expect.equal (List.repeat 3 [ [ "May" ] ])
        , test "days written day first are still sorted by year, then month" <|
            \_ ->
                [ { by = Nothing, rows = [ row "b" (OnDay "2027-01-05"), row "a" (OnDay "2026-12-31") ], totals = [ [], [] ] } ]
                    |> arrange Words.french (Arrange.sortedBy 1 asGiven)
                    |> names
                    |> Expect.equal [ [ "a", "b" ] ]
        , test "a column is sorted within each group, upward, then downward, then as given, its empty cells last" <|
            \_ ->
                List.foldl (\_ steps -> Arrange.sortedBy 1 (Maybe.withDefault asGiven (List.head steps)) :: steps) [] [ (), (), () ]
                    |> List.reverse
                    |> List.map (\arrangement -> ( Arrange.directionOf 1 arrangement, arrange Words.english arrangement groups |> names |> List.head ))
                    |> Expect.equal
                        [ ( Just Upward, Just [ "July", "May", "June" ] )
                        , ( Just Downward, Just [ "May", "July", "June" ] )
                        , ( Nothing, Just [ "May", "June", "July" ] )
                        ]
        ]
