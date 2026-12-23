module SheetTest exposing (suite)

import Expect
import Json.Decode as Decode
import Sheet exposing (Cell(..))
import Test exposing (Test, describe, test)


{-| Two answers of `read_table`, as a gateway gave them for the fruit
importer: its deals with their margin, where a deal that sold nothing has
empty cells, and what it has left to pay, gathered by supplier, where each
line opens the table that follows its contract.
-}
deals : String
deals =
    """{"agent":{"id":"0cb3b2e3-51a3-5095-976e-06fbbfad27a3","name":"Soleil Import"},"groups":[{"rows":[{"cells":[{"item":{"id":"68443f3c-afc7-5358-bd13-d58e03dfaf4b","name":"D2"}},{},{"amount":2954,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}},{},{}]},{"cells":[{"item":{"id":"eda6005a-f092-5f89-976b-93a14c4c8bdd","name":"D1"}},{"item":{"id":"9607a4b4-b5a4-564f-9e03-650543819d45","name":"A-01"}},{"amount":20952,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}},{"amount":1.164,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}},{"amount":8179.2,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}]}],"totals":[[],[],[{"amount":23906,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],[],[{"amount":8179.2,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}]]}],"headings":["Affaire","Lot vendu","Coût","Prix de revient","Marge"],"name":"Affaires","problems":[]}"""


toPay : String
toPay =
    """{"agent":{"id":"0cb3b2e3-51a3-5095-976e-06fbbfad27a3","name":"Soleil Import"},"groups":[{"by":{"item":{"id":"b9a75c3e-0183-56cb-adfa-6373f6024db0","name":"Océan Transit"}},"rows":[{"cells":[{"day":"2026-04-24"},{"item":{"id":"b9a75c3e-0183-56cb-adfa-6373f6024db0","name":"Océan Transit"}},{"amount":0,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],"opens":{"table":"a999b732-ab5d-5fc9-84a6-d213af0e94f5","with":"89fa8310-293e-5268-b434-bca7d9ecd700"}}],"totals":[[],[],[{"amount":0,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}]]},{"by":{"item":{"id":"8ef31cf7-e181-5969-bcd7-874aa9d66d24","name":"French State"}},"rows":[{"cells":[{"day":"2026-06-20"},{"item":{"id":"8ef31cf7-e181-5969-bcd7-874aa9d66d24","name":"French State"}},{"amount":341.55,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],"opens":{"table":"a999b732-ab5d-5fc9-84a6-d213af0e94f5","with":"b3b20666-1c18-509e-a842-613831ac7905"}},{"cells":[{"day":"2026-06-20"},{"item":{"id":"8ef31cf7-e181-5969-bcd7-874aa9d66d24","name":"French State"}},{"amount":569.25,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],"opens":{"table":"a999b732-ab5d-5fc9-84a6-d213af0e94f5","with":"b3b20666-1c18-509e-a842-613831ac7905"}},{"cells":[{"day":"2026-07-20"},{"item":{"id":"8ef31cf7-e181-5969-bcd7-874aa9d66d24","name":"French State"}},{"amount":181.5,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],"opens":{"table":"a999b732-ab5d-5fc9-84a6-d213af0e94f5","with":"48849380-2180-58d7-b8cb-8194c0ccaa2d"}},{"cells":[{"day":"2026-07-20"},{"item":{"id":"8ef31cf7-e181-5969-bcd7-874aa9d66d24","name":"French State"}},{"amount":7.2,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],"opens":{"table":"a999b732-ab5d-5fc9-84a6-d213af0e94f5","with":"7fe8e87a-3d2e-5cd8-bd40-722834a20718"}}],"totals":[[],[],[{"amount":1099.5,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}]]},{"by":{"item":{"id":"249125a4-cbc9-5a18-a486-30d8784c0977","name":"Entrepôts du Quai"}},"rows":[{"cells":[{"day":"2026-07-01"},{"item":{"id":"249125a4-cbc9-5a18-a486-30d8784c0977","name":"Entrepôts du Quai"}},{"amount":55.2,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],"opens":{"table":"a999b732-ab5d-5fc9-84a6-d213af0e94f5","with":"34cf96d8-d0ca-5aff-999f-dcf115a8d623"}},{"cells":[{"day":"2026-07-01"},{"item":{"id":"249125a4-cbc9-5a18-a486-30d8784c0977","name":"Entrepôts du Quai"}},{"amount":72,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],"opens":{"table":"a999b732-ab5d-5fc9-84a6-d213af0e94f5","with":"34cf96d8-d0ca-5aff-999f-dcf115a8d623"}},{"cells":[{"day":"2026-07-01"},{"item":{"id":"249125a4-cbc9-5a18-a486-30d8784c0977","name":"Entrepôts du Quai"}},{"amount":86.4,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],"opens":{"table":"a999b732-ab5d-5fc9-84a6-d213af0e94f5","with":"34cf96d8-d0ca-5aff-999f-dcf115a8d623"}},{"cells":[{"day":"2026-07-01"},{"item":{"id":"249125a4-cbc9-5a18-a486-30d8784c0977","name":"Entrepôts du Quai"}},{"amount":86.4,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],"opens":{"table":"a999b732-ab5d-5fc9-84a6-d213af0e94f5","with":"34cf96d8-d0ca-5aff-999f-dcf115a8d623"}},{"cells":[{"day":"2026-07-01"},{"item":{"id":"249125a4-cbc9-5a18-a486-30d8784c0977","name":"Entrepôts du Quai"}},{"amount":110.4,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],"opens":{"table":"a999b732-ab5d-5fc9-84a6-d213af0e94f5","with":"34cf96d8-d0ca-5aff-999f-dcf115a8d623"}}],"totals":[[],[],[{"amount":410.4,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}]]},{"by":{"item":{"id":"76e9066f-bd4f-522a-aacc-436284b54aa1","name":"Verger du Piémont"}},"rows":[{"cells":[{"day":"2026-07-03"},{"item":{"id":"76e9066f-bd4f-522a-aacc-436284b54aa1","name":"Verger du Piémont"}},{"amount":3300,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}],"opens":{"table":"a999b732-ab5d-5fc9-84a6-d213af0e94f5","with":"48849380-2180-58d7-b8cb-8194c0ccaa2d"}}],"totals":[[],[],[{"amount":3300,"unit":{"id":"0431004e-8db6-5699-a09c-0f698e713431","name":"Euro"}}]]}],"headings":["Échéance","Fournisseur","Reste dû"],"name":"Dû","problems":["The terms of the commitment 422b0070-cad1-543a-890b-d1df24e6b0f5 and the commitments made within it take 21600 more than it promises.","The terms of the commitment ecd4d539-007b-5e76-8ad4-a22d0aa2a5aa and the commitments made within it take 3000 more than it promises."]}"""


{-| What read\_table answers for a table of the position towards a State.
-}
vat : String
vat =
    """{"agent":{"id":"53e2e712-4799-57e7-b853-f504ef6be5c5","name":"Soleil Import"},"groups":[{"rows":[{"cells":[{"month":"2026-05"},{"amount":910.8,"unit":{"id":"465c473a-5499-5a70-a58e-d3478814cbd9","name":"Euro"}},{"amount":0,"unit":{"id":"465c473a-5499-5a70-a58e-d3478814cbd9","name":"Euro"}},{"amount":-910.8,"unit":{"id":"465c473a-5499-5a70-a58e-d3478814cbd9","name":"Euro"}}]},{"cells":[{"month":"2026-06"},{"amount":181.5,"unit":{"id":"465c473a-5499-5a70-a58e-d3478814cbd9","name":"Euro"}},{"amount":249.9,"unit":{"id":"465c473a-5499-5a70-a58e-d3478814cbd9","name":"Euro"}},{"amount":68.4,"unit":{"id":"465c473a-5499-5a70-a58e-d3478814cbd9","name":"Euro"}}]}],"totals":[[],[{"amount":1092.3,"unit":{"id":"465c473a-5499-5a70-a58e-d3478814cbd9","name":"Euro"}}],[{"amount":249.9,"unit":{"id":"465c473a-5499-5a70-a58e-d3478814cbd9","name":"Euro"}}],[{"amount":-842.4,"unit":{"id":"465c473a-5499-5a70-a58e-d3478814cbd9","name":"Euro"}}]]}],"headings":["Mois","Collectée","Déductible","Solde"],"name":"TVA","problems":[]}"""


{-| What read\_table answers for a table read with a contract, which it names.
-}
volumes : String
volumes =
    """{"agent":{"id":"17f6a75f-0a98-5187-99b5-5103fec582a6","name":"Soleil Import"},"groups":[{"rows":[{"cells":[{"item":{"id":"3646d7a6-6179-5aa1-8623-db606c983127","name":"Glaces du Léman"}},{"amount":1000,"unit":{"id":"b7c20f2d-1eaf-5aff-8f35-935f153aab7b","name":"Apricot purée"}},{"amount":1000,"unit":{"id":"b7c20f2d-1eaf-5aff-8f35-935f153aab7b","name":"Apricot purée"}}]}],"totals":[[],[{"amount":1000,"unit":{"id":"b7c20f2d-1eaf-5aff-8f35-935f153aab7b","name":"Apricot purée"}}],[{"amount":1000,"unit":{"id":"b7c20f2d-1eaf-5aff-8f35-935f153aab7b","name":"Apricot purée"}}]]}],"headings":["Client","Promis","Reste à appeler"],"name":"Volumes","problems":[],"with":{"id":"bb7a8a9a-601e-58af-85d6-b1ea2f21779c","name":"Sale to Glaces du Léman"}}"""


suite : Test
suite =
    describe "what the gateway answers"
        [ test "a table of deals is read, with its empty cells and the columns that have no total" <|
            \_ ->
                Decode.decodeString Sheet.sheetDecoder deals
                    |> Result.map (\sheet -> ( sheet.agent.name, sheet.headings, List.map (\g -> ( g.by, List.head g.rows |> Maybe.map .cells, List.map (List.map .amount) g.totals )) sheet.groups ))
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
                            , Just
                                { cells = [ OnDay "2026-04-24", Names ocean, Counts { amount = 0, unit = euro } ]
                                , opens = Just { table = "a999b732-ab5d-5fc9-84a6-d213af0e94f5", with = "89fa8310-293e-5268-b434-bca7d9ecd700" }
                                }
                            , True
                            )
                        )
        , test "a table of the tax of each month is read, with its months and its amounts below zero" <|
            \_ ->
                Decode.decodeString Sheet.sheetDecoder vat
                    |> Result.map (\sheet -> List.concatMap .rows sheet.groups |> List.map (\row -> ( List.head row.cells, List.filterMap amountOf row.cells )))
                    |> Expect.equal (Ok [ ( Just (InMonth "2026-05"), [ 910.8, 0, -910.8 ] ), ( Just (InMonth "2026-06"), [ 181.5, 249.9, 68.4 ] ) ])
        , test "a table read with a contract names it, and another names none" <|
            \_ ->
                [ volumes, vat ]
                    |> List.map (Decode.decodeString Sheet.sheetDecoder >> Result.map (.with >> Maybe.map .name))
                    |> Expect.equal [ Ok (Just "Sale to Glaces du Léman"), Ok Nothing ]
        , test "a table that keeps no row has no group" <|
            \_ ->
                Decode.decodeString Sheet.sheetDecoder """{"agent":{"id":"a","name":"Soleil Import"},"groups":[],"headings":["Affaire"],"name":"Affaires","problems":[]}"""
                    |> Result.map .groups
                    |> Expect.equal (Ok [])
        , test "an amount without its unit is not shown as an empty cell, in a row or as what gathers a group" <|
            \_ ->
                [ """{"rows":[{"cells":[{"amount":3}]}],"totals":[[]]}""", """{"by":{"amount":3},"rows":[{"cells":[{}]}],"totals":[[]]}""" ]
                    |> List.map (\group -> Decode.decodeString Sheet.sheetDecoder (within group) |> Result.toMaybe)
                    |> Expect.equal [ Nothing, Nothing ]
        , test "a row with fewer cells than the table has columns is not shown with empty cells" <|
            \_ ->
                Decode.decodeString Sheet.sheetDecoder (within """{"rows":[{"cells":[]}],"totals":[[]]}""")
                    |> Result.toMaybe
                    |> Expect.equal Nothing
        , test "a row that opens a table without saying what to read it with is not shown as one that opens nothing" <|
            \_ ->
                Decode.decodeString Sheet.sheetDecoder (within """{"rows":[{"cells":[{}],"opens":{"table":"a999b732-ab5d-5fc9-84a6-d213af0e94f5"}}],"totals":[[]]}""")
                    |> Result.toMaybe
                    |> Expect.equal Nothing
        , test "a row that waits for a yes says so, and a status the page does not know is not shown as an empty cell" <|
            \_ ->
                [ """{"rows":[{"cells":[{"status":"proposed"}]}],"totals":[[]]}""", """{"rows":[{"cells":[{"status":"signed"}]}],"totals":[[]]}""" ]
                    |> List.map (\group -> Decode.decodeString Sheet.sheetDecoder (within group) |> Result.map (\sheet -> List.concatMap .rows sheet.groups |> List.concatMap .cells) |> Result.toMaybe)
                    |> Expect.equal [ Just [ Stands Sheet.Proposed ], Nothing ]
        , test "the tables are listed" <|
            \_ ->
                Decode.decodeString Sheet.listDecoder """{"tables":[{"id":"0ed58ae9-3cc5-5389-b118-832470853919","name":"Affaires","needs_contract":false}]}"""
                    |> Expect.equal (Ok [ { id = "0ed58ae9-3cc5-5389-b118-832470853919", name = "Affaires", needsContract = False } ])
        , test "a refusal gives its sentence" <|
            \_ ->
                Decode.decodeString Sheet.errorDecoder """{"error":{"code":"gateway_unreachable","message":"The gateway cannot be reached."}}"""
                    |> Expect.equal (Ok "The gateway cannot be reached.")
        , test "a refusal of the engine gives the reason of each fact it refused, each once, and passes over those it took" <|
            \_ ->
                Decode.decodeString Sheet.errorDecoder """{"error":{"code":"refused","message":"The engine refused at least one message of this command."},"outcomes":[{"outcome":"processed","payload":{}},{"outcome":"refused","payload":{},"reason":"An event fulfils it."},{"outcome":"refused","payload":{},"reason":"Not sent."},{"outcome":"refused","payload":{},"reason":"Not sent."}]}"""
                    |> Expect.equal (Ok "The engine refused at least one message of this command. An event fulfils it. Not sent.")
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


amountOf : Cell -> Maybe Float
amountOf cell =
    case cell of
        Counts total ->
            Just total.amount

        Blank ->
            Nothing

        OnDay _ ->
            Nothing

        InMonth _ ->
            Nothing

        Stands _ ->
            Nothing

        Names _ ->
            Nothing
