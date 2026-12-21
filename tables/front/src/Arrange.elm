module Arrange exposing (Arrangement, Direction(..), arrange, asGiven, directionOf, searching, sortedBy, words)

{-| How its reader looks through a table: the rows that hold what is
searched, in the order of a column. Nothing is computed, so the totals stay
those of the whole table.
-}

import Sheet exposing (Cell(..), Gathered, Row, Status(..))


type Direction
    = Upward
    | Downward


type alias Arrangement =
    { search : String
    , by : Maybe ( Int, Direction )
    }


{-| Every row, in the order the gateway gave them.
-}
asGiven : Arrangement
asGiven =
    { search = "", by = Nothing }


{-| Whether some rows may be left out.
-}
searching : Arrangement -> Bool
searching arrangement =
    not (String.isEmpty (String.trim arrangement.search))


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


{-| The rows kept, sorted within their group. A group none of whose rows is
kept is left out, and one that is searched by its own name keeps them all.
-}
arrange : Arrangement -> List Gathered -> List Gathered
arrange arrangement groups =
    groups
        |> List.map
            (\group ->
                if Maybe.withDefault False (Maybe.map (holds arrangement) group.by) then
                    group

                else
                    { group | rows = List.filter (\row -> List.any (holds arrangement) row.cells) group.rows }
            )
        |> List.filter (\group -> not (List.isEmpty group.rows))
        |> List.map (\group -> { group | rows = sorted arrangement.by group.rows })


holds : Arrangement -> Cell -> Bool
holds arrangement cell =
    String.contains (String.toLower (String.trim arrangement.search)) (String.toLower (words cell))


{-| An empty cell comes last, whatever the direction.
-}
sorted : Maybe ( Int, Direction ) -> List Row -> List Row
sorted by rows =
    case by of
        Nothing ->
            rows

        Just ( column, direction ) ->
            let
                cellOf row =
                    List.drop column row.cells |> List.head |> Maybe.withDefault Blank

                ( empty, filled ) =
                    List.partition (cellOf >> (==) Blank) rows

                upward =
                    List.sortBy (cellOf >> rank) filled
            in
            (case direction of
                Upward ->
                    upward

                Downward ->
                    List.reverse upward
            )
                ++ empty


{-| Amounts are compared within a unit: kilos are neither more nor less than euros.
-}
rank : Cell -> ( String, Float )
rank cell =
    case cell of
        Blank ->
            ( "", 0 )

        OnDay _ ->
            ( words cell, 0 )

        InMonth _ ->
            ( words cell, 0 )

        Names _ ->
            ( String.toLower (words cell), 0 )

        Counts total ->
            ( total.unit.name, total.amount )

        Stands _ ->
            ( words cell, 0 )


{-| What a cell says, as it is searched for: an amount as a person types it.
-}
words : Cell -> String
words cell =
    case cell of
        Blank ->
            ""

        OnDay day ->
            day

        InMonth month ->
            month

        Names item ->
            item.name

        Counts total ->
            String.fromFloat total.amount ++ " " ++ total.unit.name

        Stands status ->
            case status of
                Proposed ->
                    "proposed"

                Validated ->
                    "validated"

                Cancelled ->
                    "cancelled"

                Auto ->
                    "auto"
