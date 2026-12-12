module Sheet exposing (Cell(..), Gathered, Listed, Ref, Sheet, Total, errorDecoder, listDecoder, sheetDecoder)

{-| A table as the gateway answers `read_table`, and the list of `list_tables`.
The page shows what it is given: it adds nothing up.
-}

import Json.Decode as Decode exposing (Decoder)


type alias Ref =
    { id : String, name : String }


{-| A table of the list. One that follows the contract given when it is read
cannot be read from the list.
-}
type alias Listed =
    { id : String, name : String, needsContract : Bool }


type Cell
    = Blank
    | OnDay String
    | Names Ref
    | Counts Total


type alias Total =
    { amount : Float, unit : Ref }


type alias Gathered =
    { by : Maybe Cell
    , rows : List (List Cell)
    , totals : List (List Total)
    }


type alias Sheet =
    { name : String
    , agent : Ref
    , headings : List String
    , groups : List Gathered
    , problems : List String
    }


listDecoder : Decoder (List Listed)
listDecoder =
    Decode.field "tables" (Decode.list (Decode.map2 (\table needs -> Listed table.id table.name needs) refDecoder (Decode.field "needs_contract" Decode.bool)))


refDecoder : Decoder Ref
refDecoder =
    Decode.map2 Ref (Decode.field "id" Decode.string) (Decode.field "name" Decode.string)


totalDecoder : Decoder Total
totalDecoder =
    Decode.map2 Total (Decode.field "amount" Decode.float) (Decode.field "unit" refDecoder)


{-| A day, an item, or an amount with its unit. A cell with none of them is
empty; an amount without its unit is not a cell.
-}
cellDecoder : Decoder Cell
cellDecoder =
    Decode.oneOf
        [ Decode.map OnDay (Decode.field "day" Decode.string)
        , Decode.map Names (Decode.field "item" refDecoder)
        , Decode.map Counts totalDecoder
        , Decode.keyValuePairs Decode.value
            |> Decode.andThen
                (\fields ->
                    if List.isEmpty fields then
                        Decode.succeed Blank

                    else
                        Decode.fail "a cell holds a day, an item, or an amount with its unit"
                )
        ]


{-| A group of a table of so many columns: each of its rows has a cell per
column, and so have its totals. What gathers it may be absent, not unreadable.
-}
gatheredDecoder : Int -> Decoder Gathered
gatheredDecoder columns =
    Decode.map3 Gathered
        (Decode.oneOf [ Decode.map Just (Decode.field "by" cellDecoder), absent "by" ])
        (Decode.field "rows" (Decode.list (wide columns cellDecoder)))
        (Decode.field "totals" (wide columns (Decode.list totalDecoder)))


{-| Nothing, when the object has no such field.
-}
absent : String -> Decoder (Maybe a)
absent field =
    Decode.maybe (Decode.field field Decode.value)
        |> Decode.andThen
            (\found ->
                case found of
                    Nothing ->
                        Decode.succeed Nothing

                    Just _ ->
                        Decode.fail ("the field " ++ field ++ " cannot be read")
            )


{-| A list of exactly so many elements.
-}
wide : Int -> Decoder a -> Decoder (List a)
wide columns decoder =
    Decode.list decoder
        |> Decode.andThen
            (\cells ->
                if List.length cells == columns then
                    Decode.succeed cells

                else
                    Decode.fail ("a line of " ++ String.fromInt (List.length cells) ++ " cells in a table of " ++ String.fromInt columns ++ " columns")
            )


sheetDecoder : Decoder Sheet
sheetDecoder =
    Decode.field "headings" (Decode.list Decode.string)
        |> Decode.andThen
            (\headings ->
                Decode.map4 (\name agent groups problems -> Sheet name agent headings groups problems)
                    (Decode.field "name" Decode.string)
                    (Decode.field "agent" refDecoder)
                    (Decode.field "groups" (Decode.list (gatheredDecoder (List.length headings))))
                    (Decode.field "problems" (Decode.list Decode.string))
            )


{-| The sentence of a refusal.
-}
errorDecoder : Decoder String
errorDecoder =
    Decode.at [ "error", "message" ] Decode.string
