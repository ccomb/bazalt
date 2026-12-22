module ColumnTest exposing (suite)

import Column
import Expect
import Sheet exposing (Cell(..), Gathered, Ref, Row, Sheet)
import Test exposing (Test, describe, test)


euro : Ref
euro =
    { id = "euro", name = "Euro" }


dollar : Ref
dollar =
    { id = "dollar", name = "US dollar" }


mango : Ref
mango =
    { id = "mango", name = "kg of mango purée" }


row : List Cell -> Row
row cells =
    { cells = cells, opens = Nothing }


of_ : Ref -> Float -> Cell
of_ unit amount =
    Counts { amount = amount, unit = unit }


sheet : List String -> List Gathered -> Sheet
sheet headings groups =
    { name = "Table", agent = { id = "a", name = "Soleil Import" }, with = Nothing, headings = headings, groups = groups, problems = [] }


{-| What is left to pay two suppliers, gathered by supplier.
-}
toPay : Sheet
toPay =
    sheet [ "Échéance", "Fournisseur", "Reste dû" ]
        [ { by = Just (Names { id = "f", name = "French State" })
          , rows =
                [ row [ OnDay "2026-06-20", Names { id = "f", name = "French State" }, of_ euro 569.25 ]
                , row [ OnDay "2026-07-20", Names { id = "f", name = "French State" }, of_ euro 7.2 ]
                ]
          , totals = [ [], [], [ { amount = 576.45, unit = euro } ] ]
          }
        , { by = Just (Names { id = "q", name = "Entrepôts du Quai" })
          , rows = [ row [ OnDay "2026-07-01", Names { id = "q", name = "Entrepôts du Quai" }, of_ euro 72 ] ]
          , totals = [ [], [], [ { amount = 72, unit = euro } ] ]
          }
        ]


{-| Orders of several things: what is promised and what is delivered.
-}
orders : List Row -> Sheet
orders rows =
    sheet [ "Produit", "Promis", "Livré" ] [ { by = Nothing, rows = rows, totals = [ [], [], [] ] } ]


suite : Test
suite =
    describe "what the page draws from the values of a column"
        [ test "a column counted in one unit says it once, for all its rows" <|
            \_ ->
                List.map .unit (Column.columns toPay) |> Expect.equal [ Nothing, Nothing, Just euro ]
        , test "a total in another unit is enough for a column to have none" <|
            \_ ->
                sheet [ "Coût" ] [ { by = Nothing, rows = [ row [ of_ euro 3 ] ], totals = [ [ { amount = 3, unit = euro }, { amount = 0, unit = dollar } ] ] } ]
                    |> Column.columns
                    |> List.map .unit
                    |> Expect.equal [ Nothing ]
        , test "the amounts of a column line up on its longest decimals, unit by unit" <|
            \_ ->
                Column.columns toPay
                    |> List.map (\column -> ( Column.decimals column euro, Column.decimals column dollar ))
                    |> Expect.equal [ ( 0, 0 ), ( 0, 0 ), ( 2, 0 ) ]
        , test "the column that only repeats the title of each group is found" <|
            \_ ->
                ( Column.gathering toPay |> Maybe.map .name, Column.gathering (orders [ row [ Blank, of_ euro 1, of_ euro 1 ] ]) )
                    |> Expect.equal ( Just "Fournisseur", Nothing )
        , test "the unit has its own column when rows count in one unit each, and no cell names it" <|
            \_ ->
                [ [ row [ Blank, of_ mango 9000, of_ mango 7200 ], row [ Blank, of_ euro 300, of_ euro 0 ] ]
                , -- named by the row
                  [ row [ Names mango, of_ mango 9000, of_ mango 7200 ], row [ Blank, of_ euro 300, of_ euro 0 ] ]
                , -- two units in one row
                  [ row [ Blank, of_ mango 9000, of_ euro 20700 ], row [ Blank, of_ euro 300, of_ euro 0 ] ]
                , -- one unit for all, said by the headings
                  [ row [ Blank, of_ euro 9000, of_ euro 7200 ], row [ Blank, of_ euro 300, of_ euro 0 ] ]
                ]
                    |> List.map (orders >> Column.unitApart)
                    |> Expect.equal [ True, False, False, False ]
        , test "totals that do not list the same units side by side keep their units beside them" <|
            \_ ->
                sheet [ "Promis", "Livré" ]
                    [ { by = Nothing
                      , rows = [ row [ of_ mango 9000, of_ mango 7200 ], row [ of_ euro 300, of_ euro 0 ] ]
                      , totals = [ [ { amount = 9000, unit = mango }, { amount = 300, unit = euro } ], [ { amount = 0, unit = euro }, { amount = 7200, unit = mango } ] ]
                      }
                    ]
                    |> Column.unitApart
                    |> Expect.equal False
        , test "an amount keeps every digit, in threes, with the decimals its column needs" <|
            \_ ->
                [ Column.digits "." 0 21600, Column.digits "." 2 7.2, Column.digits "." 0 1.164, Column.digits "." 0 -910.8, Column.digits "." 0 999, Column.digits "." 0 1234567 ]
                    |> List.map (String.replace "\u{202F}" "_")
                    |> Expect.equal [ "21_600", "7.20", "1.164", "−910.8", "999", "1_234_567" ]
        , test "the mark before the decimals is that of the language" <|
            \_ -> Column.digits "," 2 7.2 |> Expect.equal "7,20"
        , test "an amount too large for its digits to be written one by one is left as it is" <|
            \_ -> Column.digits "." 2 1.5e21 |> Expect.equal "1.5e+21"
        ]
