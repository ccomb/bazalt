module SheetTest exposing (suite)

import Expect
import Json.Decode as Decode
import Sheet exposing (Cell(..))
import Test exposing (Test, describe, test)


{-| Two answers of `read_table`, as a gateway gave them for the fruit
importer: its deals with their margin, where a deal that sold nothing has
empty cells, and what it has left to pay, gathered by supplier.
-}
deals : String
deals =
    """{"agent":{"id":"0cb3b2e3-51a3-5095-976e-06fbbfad27a3","name":"Soleil Import"},"groups":[{"rows":[[{"item":{"id":"68443f3c-afc7-5358-bd13-d58e03dfaf4b","name":"D2"}},{},{"amount":2954,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}},{},{}],[{"item":{"id":"eda6005a-f092-5f89-976b-93a14c4c8bdd","name":"D1"}},{"item":{"id":"9607a4b4-b5a4-564f-9e03-650543819d45","name":"A-01"}},{"amount":20952,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}},{"amount":1.164,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}},{"amount":8179.2,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}]],"totals":[[],[],[{"amount":23906,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],[],[{"amount":8179.2,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}]]}],"headings":["Affaire","Lot vendu","Coût","Prix de revient","Marge"],"name":"Affaires","problems":[]}"""


toPay : String
toPay =
    """{"agent":{"id":"0cb3b2e3-51a3-5095-976e-06fbbfad27a3","name":"Soleil Import"},"groups":[{"by":{"item":{"id":"b9a75c3e-0183-56cb-adfa-6373f6024db0","name":"Océan Transit"}},"rows":[[{"day":"2026-04-24"},{"item":{"id":"b9a75c3e-0183-56cb-adfa-6373f6024db0","name":"Océan Transit"}},{"amount":0,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}]],"totals":[[],[],[{"amount":0,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}]]},{"by":{"item":{"id":"8ef31cf7-e181-5969-bcd7-874aa9d66d24","name":"French State"}},"rows":[[{"day":"2026-06-20"},{"item":{"id":"8ef31cf7-e181-5969-bcd7-874aa9d66d24","name":"French State"}},{"amount":341.55,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],[{"day":"2026-06-20"},{"item":{"id":"8ef31cf7-e181-5969-bcd7-874aa9d66d24","name":"French State"}},{"amount":569.25,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],[{"day":"2026-07-20"},{"item":{"id":"8ef31cf7-e181-5969-bcd7-874aa9d66d24","name":"French State"}},{"amount":181.5,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],[{"day":"2026-07-20"},{"item":{"id":"8ef31cf7-e181-5969-bcd7-874aa9d66d24","name":"French State"}},{"amount":7.2,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}]],"totals":[[],[],[{"amount":1099.5,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}]]},{"by":{"item":{"id":"249125a4-cbc9-5a18-a486-30d8784c0977","name":"Entrepôts du Quai"}},"rows":[[{"day":"2026-07-01"},{"item":{"id":"249125a4-cbc9-5a18-a486-30d8784c0977","name":"Entrepôts du Quai"}},{"amount":55.2,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],[{"day":"2026-07-01"},{"item":{"id":"249125a4-cbc9-5a18-a486-30d8784c0977","name":"Entrepôts du Quai"}},{"amount":72,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],[{"day":"2026-07-01"},{"item":{"id":"249125a4-cbc9-5a18-a486-30d8784c0977","name":"Entrepôts du Quai"}},{"amount":86.4,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],[{"day":"2026-07-01"},{"item":{"id":"249125a4-cbc9-5a18-a486-30d8784c0977","name":"Entrepôts du Quai"}},{"amount":86.4,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],[{"day":"2026-07-01"},{"item":{"id":"249125a4-cbc9-5a18-a486-30d8784c0977","name":"Entrepôts du Quai"}},{"amount":110.4,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}]],"totals":[[],[],[{"amount":410.4,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}]]},{"by":{"item":{"id":"76e9066f-bd4f-522a-aacc-436284b54aa1","name":"Verger du Piémont"}},"rows":[[{"day":"2026-07-03"},{"item":{"id":"76e9066f-bd4f-522a-aacc-436284b54aa1","name":"Verger du Piémont"}},{"amount":3300,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}]],"totals":[[],[],[{"amount":3300,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}]]}],"headings":["Échéance","Fournisseur","Reste dû"],"name":"À payer","problems":["The terms of the commitment 422b0070-cad1-543a-890b-d1df24e6b0f5 and the commitments made within it take 21600 more than it promises.","The terms of the commitment ecd4d539-007b-5e76-8ad4-a22d0aa2a5aa and the commitments made within it take 3000 more than it promises."]}"""


suite : Test
suite =
    describe "what the gateway answers"
        [ test "a table of deals is read, with its empty cells and the columns that have no total" <|
            \_ ->
                Decode.decodeString Sheet.sheetDecoder deals
                    |> Result.map (\sheet -> ( sheet.agent.name, sheet.headings, List.map (\g -> ( g.by, List.head g.rows, List.map (List.map .amount) g.totals )) sheet.groups ))
                    |> Expect.equal
                        (Ok
                            ( "Soleil Import"
                            , [ "Affaire", "Lot vendu", "Coût", "Prix de revient", "Marge" ]
                            , [ ( Nothing
                                , Just [ Names { id = "68443f3c-afc7-5358-bd13-d58e03dfaf4b", name = "D2" }, Blank, Counts { amount = 2954, unit = euro }, Blank, Blank ]
                                , [ [], [], [ 23906 ], [], [ 8179.2 ] ]
                                )
                              ]
                            )
                        )
        , test "a table gathered by supplier is read, with its days and what could not be computed" <|
            \_ ->
                Decode.decodeString Sheet.sheetDecoder toPay
                    |> Result.map (\sheet -> ( List.filterMap .by sheet.groups |> List.head, List.concatMap .rows sheet.groups |> List.head, List.length sheet.problems > 0 ))
                    |> Expect.equal
                        (Ok
                            ( Just (Names ocean)
                            , Just [ OnDay "2026-04-24", Names ocean, Counts { amount = 0, unit = euro } ]
                            , True
                            )
                        )
        , test "a table that keeps no row has no group" <|
            \_ ->
                Decode.decodeString Sheet.sheetDecoder """{"agent":{"id":"a","name":"Soleil Import"},"groups":[],"headings":["Affaire"],"name":"Affaires","problems":[]}"""
                    |> Result.map .groups
                    |> Expect.equal (Ok [])
        , test "an amount without its unit is not shown as an empty cell, in a row or as what gathers a group" <|
            \_ ->
                [ """{"rows":[[{"amount":3}]],"totals":[[]]}""", """{"by":{"amount":3},"rows":[[{}]],"totals":[[]]}""" ]
                    |> List.map (\group -> Decode.decodeString Sheet.sheetDecoder (within group) |> Result.toMaybe)
                    |> Expect.equal [ Nothing, Nothing ]
        , test "a row with fewer cells than the table has columns is not shown with empty cells" <|
            \_ ->
                Decode.decodeString Sheet.sheetDecoder (within """{"rows":[[]],"totals":[[]]}""")
                    |> Result.toMaybe
                    |> Expect.equal Nothing
        , test "the tables are listed" <|
            \_ ->
                Decode.decodeString Sheet.listDecoder """{"tables":[{"id":"0ed58ae9-3cc5-5389-b118-832470853919","name":"Affaires","needs_contract":false}]}"""
                    |> Expect.equal (Ok [ { id = "0ed58ae9-3cc5-5389-b118-832470853919", name = "Affaires", needsContract = False } ])
        , test "a refusal gives its sentence" <|
            \_ ->
                Decode.decodeString Sheet.errorDecoder """{"error":{"code":"gateway_unreachable","message":"The gateway cannot be reached."}}"""
                    |> Expect.equal (Ok "The gateway cannot be reached.")
        ]


{-| A table of one column that holds that one group.
-}
within : String -> String
within group =
    """{"agent":{"id":"a","name":"Soleil Import"},"groups":[""" ++ group ++ """],"headings":["Coût"],"name":"Affaires","problems":[]}"""


euro : Sheet.Ref
euro =
    { id = "0431004e-8db6-5699-a09c-0f698e713431", name = "Euro" }


ocean : Sheet.Ref
ocean =
    { id = "b9a75c3e-0183-56cb-adfa-6373f6024db0", name = "Océan Transit" }
