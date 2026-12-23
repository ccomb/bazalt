module Sheet exposing (Cell(..), Gathered, Listed, Opened, Ref, Row, Sheet, Status(..), Total, errorDecoder, listDecoder, optional, refDecoder, sheetDecoder, waits)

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
    | InMonth String
    | Names Ref
    | Counts Total
    | Stands Status


{-| Whether a row counts: what is proposed waits for a yes, and no total counts it.
-}
type Status
    = Proposed
    | Validated
    | Cancelled
    | Auto


type alias Total =
    { amount : Float, unit : Ref }


{-| A row: its cells, and the table it opens when it opens one.
-}
type alias Row =
    { cells : List Cell
    , opens : Maybe Opened
    }


{-| A table to read with a contract.
-}
type alias Opened =
    { table : String, with : String }


type alias Gathered =
    { by : Maybe Cell
    , rows : List Row
    , totals : List (List Total)
    }


{-| A table that follows a contract names it.
-}
type alias Sheet =
    { name : String
    , agent : Ref
    , with : Maybe Ref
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


statusDecoder : Decoder Status
statusDecoder =
    Decode.string
        |> Decode.andThen
            (\status ->
                case status of
                    "proposed" ->
                        Decode.succeed Proposed

                    "validated" ->
                        Decode.succeed Validated

                    "cancelled" ->
                        Decode.succeed Cancelled

                    "auto" ->
                        Decode.succeed Auto

                    _ ->
                        Decode.fail ("an unknown status: " ++ status)
            )


totalDecoder : Decoder Total
totalDecoder =
    Decode.map2 Total (Decode.field "amount" Decode.float) (Decode.field "unit" refDecoder)


{-| A day, a month, an item, an amount with its unit, or a status. A cell with none
of them is empty; an amount without its unit is not a cell, nor is a status the page
does not know.
-}
cellDecoder : Decoder Cell
cellDecoder =
    Decode.oneOf
        [ Decode.map OnDay (Decode.field "day" Decode.string)
        , Decode.map InMonth (Decode.field "month" Decode.string)
        , Decode.map Names (Decode.field "item" refDecoder)
        , Decode.map Counts totalDecoder
        , Decode.map Stands (Decode.field "status" statusDecoder)
        , Decode.keyValuePairs Decode.value
            |> Decode.andThen
                (\fields ->
                    if List.isEmpty fields then
                        Decode.succeed Blank

                    else
                        Decode.fail "a cell holds a day, a month, an item, an amount with its unit, or a status"
                )
        ]


{-| A group of a table of so many columns: each of its rows has a cell per
column, and so have its totals. What gathers it may be absent, not unreadable.
-}
gatheredDecoder : Int -> Decoder Gathered
gatheredDecoder columns =
    Decode.map3 Gathered
        (optional "by" cellDecoder)
        (Decode.field "rows"
            (Decode.list
                (Decode.map2 Row
                    (Decode.field "cells" (wide columns cellDecoder))
                    (optional "opens" (Decode.map2 Opened (Decode.field "table" Decode.string) (Decode.field "with" Decode.string)))
                )
            )
        )
        (Decode.field "totals" (wide columns (Decode.list totalDecoder)))


{-| A field that may be absent, not unreadable.
-}
optional : String -> Decoder a -> Decoder (Maybe a)
optional field decoder =
    Decode.maybe (Decode.field field Decode.value)
        |> Decode.andThen
            (\found ->
                case found of
                    Nothing ->
                        Decode.succeed Nothing

                    Just _ ->
                        Decode.map Just (Decode.field field decoder)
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
                Decode.map5 (\name agent with groups problems -> Sheet name agent with headings groups problems)
                    (Decode.field "name" Decode.string)
                    (Decode.field "agent" refDecoder)
                    (optional "with" refDecoder)
                    (Decode.field "groups" (Decode.list (gatheredDecoder (List.length headings))))
                    (Decode.field "problems" (Decode.list Decode.string))
            )


{-| The sentence of a refusal, then why the engine refused each fact it did. What
follows a refused fact is refused for one same reason, said once.
-}
errorDecoder : Decoder String
errorDecoder =
    Decode.map2 (\said reasons -> String.join " " (said :: once (List.filterMap identity reasons)))
        (Decode.at [ "error", "message" ] Decode.string)
        (optional "outcomes" (Decode.list (optional "reason" Decode.string)) |> Decode.map (Maybe.withDefault []))


once : List String -> List String
once =
    List.foldr (\said others -> said :: List.filter ((/=) said) others) []


{-| Whether a row waits for a yes: a table that shows such rows has a column
that says so.
-}
waits : Row -> Bool
waits row =
    List.member (Stands Proposed) row.cells
