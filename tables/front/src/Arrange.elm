module Arrange exposing (Arrangement, Direction(..), arrange, asGiven, directionOf, searching, sortedBy)

{-| How its reader looks through a table: the rows that hold what is
searched, or those that wait for a yes, in the order of a column. Nothing is computed, so the totals stay
those of the whole table.
-}

import Column
import Sheet exposing (Cell(..), Gathered, Row)


type Direction
    = Upward
    | Downward


type alias Arrangement =
    { search : String
    , waiting : Bool
    , by : Maybe ( Int, Direction )
    }


{-| Every row, in the order the gateway gave them.
-}
asGiven : Arrangement
asGiven =
    { search = "", waiting = False, by = Nothing }


{-| Whether some rows may be left out.
-}
searching : Arrangement -> Bool
searching arrangement =
    arrangement.waiting || not (String.isEmpty (String.trim arrangement.search))


{-| The order after a column is asked for: upward, then downward, then as given.
-}
sortedBy : Int -> Arrangement -> Arrangement
sortedBy column arrangement =
    { arrangement
        | by =
            case directionOf column arrangement of
                Nothing ->
                    Just ( column, Upward )

                Just Upward ->
                    Just ( column, Downward )

                Just Downward ->
                    Nothing
    }


directionOf : Int -> Arrangement -> Maybe Direction
directionOf column arrangement =
    arrangement.by
        |> Maybe.andThen
            (\( by, direction ) ->
                if by == column then
                    Just direction

                else
                    Nothing
            )


{-| The rows kept, sorted within their group, given what each cell says. A
group none of whose rows is kept is left out, and one that is searched by its
own name keeps them all.
-}
arrange : (Cell -> String) -> Arrangement -> List Gathered -> List Gathered
arrange said arrangement groups =
    let
        holds =
            said >> plain >> String.contains (unpadded (plain arrangement.search))
    in
    groups
        |> List.map (\group -> { group | rows = List.filter (\row -> Sheet.waits row || not arrangement.waiting) group.rows })
        |> List.map
            (\group ->
                if Maybe.withDefault False (Maybe.map holds group.by) then
                    group

                else
                    { group | rows = List.filter (\row -> List.any holds row.cells) group.rows }
            )
        |> List.filter (\group -> not (List.isEmpty group.rows))
        |> List.map (\group -> { group | rows = sorted said arrangement.by group.rows })


{-| What is compared: neither the case nor the spaces count, so that 21 600
is found as it is shown and as it is typed, and a decimal mark is a point or a
comma, whatever the language.
-}
plain : String -> String
plain =
    String.toLower >> String.words >> String.concat >> String.replace "\u{202F}" "" >> String.replace "−" "-" >> String.replace "," "."


{-| The decimals a column adds to line up are not part of the amount: 7.20 is
searched as 7.2. What is not an amount is searched as it is.
-}
unpadded : String -> String
unpadded search =
    if String.all (\c -> Char.isDigit c || c == '.' || c == '-') search && String.contains "." search && (String.endsWith "0" search || String.endsWith "." search) then
        unpadded (String.dropRight 1 search)

    else
        search


{-| An empty cell comes last, whatever the direction.
-}
sorted : (Cell -> String) -> Maybe ( Int, Direction ) -> List Row -> List Row
sorted said by rows =
    case by of
        Nothing ->
            rows

        Just ( column, direction ) ->
            let
                cellOf row =
                    Column.at column row |> Maybe.withDefault Blank

                ( empty, filled ) =
                    List.partition (cellOf >> (==) Blank) rows

                upward =
                    List.sortBy (cellOf >> rank said) filled
            in
            (case direction of
                Upward ->
                    upward

                Downward ->
                    List.reverse upward
            )
                ++ empty


{-| Amounts are compared within a unit: kilos are neither more nor less than
euros. A day and a month are compared as the gateway writes them, year first.
-}
rank : (Cell -> String) -> Cell -> ( String, Float )
rank said cell =
    case cell of
        Blank ->
            ( "", 0 )

        OnDay day ->
            ( day, 0 )

        InMonth month ->
            ( month, 0 )

        Names item ->
            ( String.toLower item.name, 0 )

        Counts total ->
            ( total.unit.name, total.amount )

        Stands _ ->
            ( said cell, 0 )
