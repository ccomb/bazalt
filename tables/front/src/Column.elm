module Column exposing (Column, at, columns, decimals, digits, gathering, isUnitTold, totalsOf, unitApart, unitOf)

{-| What the page draws from the values of a column, so that nothing is
written twice: the unit all its amounts share, how many decimals they need,
and whether the title of each group already says it.
-}

import Dict exposing (Dict)
import Sheet exposing (Cell(..), Gathered, Ref, Row, Sheet, Total)


type alias Column =
    { index : Int
    , name : String

    -- every amount of the column, its totals included
    , amounts : List Total

    -- the one resource type all of them are counted in
    , unit : Maybe Ref

    -- how many decimals they need, by the identifier of their unit
    , decimals : Dict String Int
    }


columns : Sheet -> List Column
columns sheet =
    let
        amountsOf index =
            List.concatMap (.rows >> List.filterMap (at index >> Maybe.andThen amount)) sheet.groups
                ++ List.concatMap (totalsOf index) sheet.groups
    in
    List.indexedMap
        (\index name ->
            let
                amounts =
                    amountsOf index
            in
            { index = index
            , name = name
            , amounts = amounts
            , unit =
                case amounts of
                    [] ->
                        Nothing

                    first :: others ->
                        if List.all (.unit >> (==) first.unit) others then
                            Just first.unit

                        else
                            Nothing
            , decimals = List.foldl (\total -> Dict.update total.unit.id (Maybe.withDefault 0 >> max (decimalsOf total.amount) >> Just)) Dict.empty amounts
            }
        )
        sheet.headings


at : Int -> Row -> Maybe Cell
at index row =
    List.drop index row.cells |> List.head


totalsOf : Int -> Gathered -> List Total
totalsOf index group =
    List.drop index group.totals |> List.head |> Maybe.withDefault []


amount : Cell -> Maybe Total
amount cell =
    case cell of
        Counts total ->
            Just total

        Blank ->
            Nothing

        OnDay _ ->
            Nothing

        InMonth _ ->
            Nothing

        Names _ ->
            Nothing

        Stands _ ->
            Nothing


{-| The column that only repeats the title of each group.
-}
gathering : Sheet -> Maybe Column
gathering sheet =
    let
        repeats column group =
            group.by /= Nothing && List.all (\row -> at column.index row == group.by) group.rows
    in
    if List.isEmpty sheet.groups then
        Nothing

    else
        columns sheet |> List.filter (\column -> List.all (repeats column) sheet.groups) |> List.head


{-| Whether an amount needs no unit beside it: its column has one, or its row
names what is counted.
-}
isUnitTold : Column -> Row -> Total -> Bool
isUnitTold column row total =
    column.unit /= Nothing || List.member (Names total.unit) row.cells


{-| Whether the unit takes a column of its own: the amounts of the table are
in several, those of one row in only one, which no other cell names.
-}
unitApart : Sheet -> Bool
unitApart sheet =
    let
        rows =
            List.concatMap .rows sheet.groups

        inOneUnit row =
            case unitsOf row of
                [] ->
                    True

                first :: others ->
                    List.all ((==) first) others && not (List.member (Names first) row.cells)

        sameUnits group =
            case List.filter (List.isEmpty >> not) group.totals |> List.map (List.map .unit) of
                [] ->
                    True

                first :: others ->
                    List.all ((==) first) others
    in
    List.any (\column -> not (List.isEmpty column.amounts) && column.unit == Nothing) (columns sheet)
        && List.all inOneUnit rows
        && List.all sameUnits sheet.groups


{-| What the amounts of a row are counted in, when they are in one unit.
-}
unitOf : Row -> Maybe Ref
unitOf =
    unitsOf >> List.head


unitsOf : Row -> List Ref
unitsOf row =
    List.filterMap (amount >> Maybe.map .unit) row.cells


{-| How many decimals the amounts of a column need in one unit, so that they
line up: 7.2 beside 569.25 is written 7.20.
-}
decimals : Column -> Ref -> Int
decimals column unit =
    Dict.get unit.id column.decimals |> Maybe.withDefault 0


decimalsOf : Float -> Int
decimalsOf =
    split >> Maybe.map (Tuple.second >> String.length) >> Maybe.withDefault 0


{-| An amount with its digits in threes, every one of them kept, and at least
so many decimals after the mark given.
-}
digits : String -> Int -> Float -> String
digits mark least number =
    case split number of
        Just ( whole, rest ) ->
            (if number < 0 then
                "−"

             else
                ""
            )
                ++ threes whole
                ++ (case String.padRight least '0' rest of
                        "" ->
                            ""

                        padded ->
                            mark ++ padded
                   )

        Nothing ->
            String.fromFloat number


{-| The digits before the decimal point and those after it, without the sign.
A number so large or so small that it is written with an exponent has none.
-}
split : Float -> Maybe ( String, String )
split number =
    let
        ( whole, rest ) =
            case String.split "." (String.fromFloat (abs number)) of
                before :: after ->
                    ( before, String.concat after )

                [] ->
                    ( "", "" )
    in
    if String.all Char.isDigit (whole ++ rest) then
        Just ( whole, rest )

    else
        Nothing


{-| Groups of three digits, kept together by narrow spaces no line breaks at.
-}
threes : String -> String
threes whole =
    if String.length whole > 3 then
        threes (String.dropRight 3 whole) ++ "\u{202F}" ++ String.right 3 whole

    else
        whole
