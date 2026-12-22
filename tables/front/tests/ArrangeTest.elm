module ArrangeTest exposing (suite)

import Arrange exposing (Direction(..), asGiven)
import Expect
import Sheet exposing (Cell(..), Gathered, Row)
import Test exposing (Test, describe, test)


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
    List.map (.rows >> List.map (.cells >> List.head >> Maybe.map Arrange.words >> Maybe.withDefault ""))


suite : Test
suite =
    describe "how its reader looks through a table"
        [ test "a table is shown as the gateway gave it until its reader asks for something" <|
            \_ -> Arrange.arrange asGiven groups |> Expect.equal groups
        , test "the rows that hold what is searched are kept, whatever the case, and a group with none left is not shown" <|
            \_ ->
                [ "MAY", " 569.25 ", "storage" ]
                    |> List.map (\search -> Arrange.arrange { asGiven | search = search } groups |> names)
                    |> Expect.equal [ [ [ "May" ], [ "Storage of May" ] ], [ [ "May" ] ], [ [ "Storage of May" ] ] ]
        , test "an amount is found as it is shown, its digits in threes and its decimals lined up" <|
            \_ ->
                [ "7.20", "21 600", "21\u{202F}600", "−21 600.00", "7.21" ]
                    |> List.map
                        (\search ->
                            Arrange.arrange { asGiven | search = search } [ { by = Nothing, rows = [ row "July" (euros 7.2), row "August" (euros -21600) ], totals = [ [], [] ] } ]
                                |> names
                        )
                    |> Expect.equal [ [ [ "July" ] ], [ [ "August" ] ], [ [ "August" ] ], [ [ "August" ] ], [] ]
        , test "a group searched by its name keeps all its rows" <|
            \_ -> Arrange.arrange { asGiven | search = "french" } groups |> names |> Expect.equal [ [ "May", "June", "July" ] ]
        , test "a column is sorted within each group, upward, then downward, then as given, its empty cells last" <|
            \_ ->
                List.foldl (\_ steps -> Arrange.sortedBy 1 (Maybe.withDefault asGiven (List.head steps)) :: steps) [] [ (), (), () ]
                    |> List.reverse
                    |> List.map (\arrangement -> ( Arrange.directionOf 1 arrangement, Arrange.arrange arrangement groups |> names |> List.head ))
                    |> Expect.equal
                        [ ( Just Upward, Just [ "July", "May", "June" ] )
                        , ( Just Downward, Just [ "May", "July", "June" ] )
                        , ( Nothing, Just [ "May", "June", "July" ] )
                        ]
        ]
