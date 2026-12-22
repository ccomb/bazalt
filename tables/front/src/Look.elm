module Look exposing (boolean, glance, opening, problems, table, waiting)

{-| How a table looks: in full, and at a glance. Bulma gives the look, and the
gateway every figure.
-}

import Arrange exposing (Arrangement, Direction(..))
import Column exposing (Column)
import Html exposing (Html, a, button, details, div, input, li, p, span, summary, tbody, td, text, tfoot, th, thead, tr, ul)
import Html.Attributes as Attr exposing (class, classList, colspan, href, type_, value)
import Html.Events exposing (onClick, onInput)
import Sheet exposing (Cell(..), Gathered, Opened, Row, Sheet, Status(..), Total)


{-| The address of the table a row opens.
-}
opening : Opened -> String
opening opened =
    "#" ++ opened.table ++ "/" ++ opened.with


waiting : Html msg
waiting =
    div [ class "skeleton-lines", Attr.attribute "aria-label" "Loading" ] (List.repeat 4 (div [] []))


{-| What a table says in a few lines: the last total of each group, or every
total of a table in one group, how many rows it holds, and what asks for
attention.
-}
glance : Sheet -> Html msg
glance sheet =
    let
        totalled =
            Column.columns sheet |> List.filter (\column -> List.any (totalsOf column >> List.isEmpty >> not) sheet.groups)

        line name totals =
            div [ class "is-flex is-justify-content-space-between mb-1" ]
                [ span [] [ text name ], div [ class "has-text-right" ] totals ]

        amounts column =
            totalsOf column >> List.map (\total -> div [] [ counted Beside column total ])

        lines =
            case ( sheet.groups, List.reverse totalled ) of
                ( [ only ], _ ) ->
                    -- a column that adds up many kinds of things says nothing at a glance
                    List.filter (\column -> List.length (totalsOf column only) <= few) totalled
                        |> List.map (\column -> line column.name (amounts column only))

                ( groups, last :: _ ) ->
                    p [ class "quiet is-size-7 mb-1" ] [ text last.name ]
                        :: List.map (\group -> line (Maybe.map Arrange.words group.by |> Maybe.withDefault "") (amounts last group)) (List.take few groups)
                        ++ (if List.length groups > few then
                                [ p [ class "quiet is-size-7" ] [ text ("and " ++ String.fromInt (List.length groups - few) ++ " more") ] ]

                            else
                                []
                           )

                _ ->
                    []

        proposed =
            waitingRows sheet
    in
    div []
        [ div [ class "mb-3" ] lines
        , div [ class "tags" ]
            (span [ class "tag" ] [ text (count (List.length (List.concatMap .rows sheet.groups)) "row") ]
                :: (if proposed > 0 then
                        [ span [ class "tag is-warning" ] [ text (String.fromInt proposed ++ " to approve") ] ]

                    else
                        []
                   )
                ++ (if List.isEmpty sheet.problems then
                        []

                    else
                        [ span [ class "tag is-danger is-light" ] [ text (count (List.length sheet.problems) "problem") ] ]
                   )
            )
        ]


{-| How many lines a tile shows of the same thing.
-}
few : Int
few =
    4


totalsOf : Column -> Gathered -> List Total
totalsOf column =
    Column.totalsOf column.index


boolean : Bool -> String
boolean yes =
    if yes then
        "true"

    else
        "false"


{-| So many of something, in the plural when there is not one of them.
-}
count : Int -> String -> String
count n noun =
    String.fromInt n
        ++ " "
        ++ noun
        ++ (if n == 1 then
                ""

            else
                "s"
           )


waitingRows : Sheet -> Int
waitingRows sheet =
    List.concatMap .rows sheet.groups |> List.filter (.cells >> List.member (Stands Proposed)) |> List.length


{-| What could not be computed, above the figures it is missing from.
-}
problems : List String -> Html msg
problems sentences =
    if List.isEmpty sentences then
        text ""

    else
        details [ class "message is-warning mb-4" ]
            [ summary [ class "message-body is-clickable py-3" ] [ text (count (List.length sentences) "problem" ++ ": some figures are missing or to check") ]
            , div [ class "message-body content pt-0" ] [ ul [ class "mt-0" ] (List.map (\sentence -> li [] [ text sentence ]) sentences) ]
            ]


{-| The table, with what to look for in it. Its totals are those of all its
rows: they are not shown while some are left out.
-}
table : { search : String -> msg, sort : Int -> msg } -> Arrangement -> Sheet -> Html msg
table { search, sort } arrangement sheet =
    let
        kept =
            Arrange.arrange arrangement sheet.groups

        size groups =
            List.sum (List.map (.rows >> List.length) groups)

        whole =
            not (Arrange.searching arrangement)

        proposed =
            waitingRows sheet

        layout =
            layoutOf sheet

        -- asked for twice, what waits for a yes is no longer searched
        waits =
            Arrange.words (Stands Proposed)

        toggled word =
            if arrangement.search == word then
                ""

            else
                word
    in
    div []
        [ div [ class "bar mb-3" ]
            ([ input [ class "input is-small", Attr.style "max-width" "20rem", type_ "search", Attr.placeholder "Search in this table", Attr.attribute "aria-label" "Search in this table", value arrangement.search, onInput search ] []
             , span [ class "quiet is-size-7", Attr.attribute "role" "status" ]
                [ text
                    (if whole then
                        count (size sheet.groups) "row"

                     else
                        String.fromInt (size kept) ++ " of " ++ count (size sheet.groups) "row" ++ ", totals hidden"
                    )
                ]
             ]
                ++ (if proposed > 0 then
                        [ button [ class "tag is-warning", type_ "button", Attr.attribute "aria-pressed" (boolean (arrangement.search == waits)), onClick (search (toggled waits)) ] [ text (String.fromInt proposed ++ " to approve") ] ]

                    else
                        []
                   )
            )
        , Html.table [ class "table is-fullwidth is-hoverable sheet" ]
            (thead []
                [ tr []
                    (withUnit layout
                        (th [ Attr.attribute "scope" "col", class "is-hidden-mobile" ] [ span [ class "unit ml-0" ] [ text "Counted in" ] ])
                        (heading sort arrangement)
                    )
                ]
                :: List.map (gathered whole layout) kept
                ++ (case ( whole, sheet.groups ) of
                        ( True, [ only ] ) ->
                            if only.by == Nothing && List.length only.rows > 1 && not (List.all List.isEmpty only.totals) then
                                [ tfoot [] [ tr [] (withUnit layout (td [ class "kept is-hidden-mobile" ] (unitsUnder only)) (\column -> td [ class "counted", headed column ] (stacked layout column only))) ] ]

                            else
                                []

                        _ ->
                            []
                   )
            )
        ]


{-| How the columns are laid: the name of what gathers the rows, the columns
without the one that only repeats it, and whether the unit has its own.
-}
type alias Layout =
    { title : Maybe String
    , columns : List Column
    , unitApart : Bool
    }


{-| The column that repeats the title stays when no other could hold it.
-}
layoutOf : Sheet -> Layout
layoutOf sheet =
    let
        columns =
            Column.columns sheet

        whole =
            { title = Nothing, columns = columns, unitApart = Column.unitApart sheet }
    in
    case Column.gathering sheet of
        Nothing ->
            whole

        Just repeated ->
            let
                others =
                    List.filter (.index >> (/=) repeated.index) columns
            in
            if leading others > 0 then
                { whole | title = Just repeated.name, columns = others }

            else
                whole


{-| The cells of a line, with that of the unit before the first amount.
-}
withUnit : Layout -> Html msg -> (Column -> Html msg) -> List (Html msg)
withUnit layout unit cell =
    let
        before =
            leading layout.columns
    in
    if layout.unitApart then
        List.map cell (List.take before layout.columns) ++ unit :: List.map cell (List.drop before layout.columns)

    else
        List.map cell layout.columns


{-| The units of the totals of a group, one under the other, each on the line
of its amounts: no line may break.
-}
unitsUnder : Gathered -> List (Html msg)
unitsUnder group =
    List.filter (List.isEmpty >> not) group.totals
        |> List.head
        |> Maybe.withDefault []
        |> List.map (\total -> div [ class "unit ml-0" ] [ text total.unit.name ])


{-| How many columns come before the first amounts: a title spans them.
-}
leading : List Column -> Int
leading columns =
    case columns of
        [] ->
            0

        first :: others ->
            if List.isEmpty first.amounts then
                1 + leading others

            else
                0


heading : (Int -> msg) -> Arrangement -> Column -> Html msg
heading sort arrangement column =
    let
        ( order, arrow ) =
            case Arrange.directionOf column.index arrangement of
                Just Upward ->
                    ( "ascending", " ▲" )

                Just Downward ->
                    ( "descending", " ▼" )

                Nothing ->
                    ( "none", "" )
    in
    th [ classList [ ( "counted", not (List.isEmpty column.amounts) ) ], Attr.attribute "aria-sort" order, Attr.attribute "scope" "col" ]
        [ button [ type_ "button", onClick (sort column.index) ]
            (text column.name
                :: (case column.unit of
                        Just unit ->
                            [ span [ class "unit" ] [ text unit.name ] ]

                        Nothing ->
                            []
                   )
                ++ [ text arrow ]
            )
        ]


{-| A group: what gathers it, on a line that also gives its totals, then its
rows. When the first column already counts, the totals take the next line:
the title would stand in the place of its own.
-}
gathered : Bool -> Layout -> Gathered -> Html msg
gathered whole layout group =
    let
        spanned =
            leading layout.columns

        width =
            if spanned > 0 then
                spanned

            else if layout.unitApart then
                List.length layout.columns + 1

            else
                List.length layout.columns

        ifWhole said =
            if whole then
                said

            else
                []

        title =
            th [ colspan width, Attr.attribute "scope" "rowgroup" ]
                ((case layout.title of
                    Just name ->
                        [ span [ class "unit ml-0 mr-2" ] [ text name ] ]

                    Nothing ->
                        []
                 )
                    ++ [ text (Maybe.map Arrange.words group.by |> Maybe.withDefault "") ]
                )

        -- the title stands for the columns it spans, the unit is the first after it
        after =
            { layout | columns = List.drop spanned layout.columns }

        totals =
            withUnit after (td [ class "kept is-hidden-mobile" ] (ifWhole (unitsUnder group))) (\column -> td [ class "counted", headed column ] (ifWhole (stacked layout column group)))
    in
    tbody []
        ((if group.by == Nothing then
            []

          else if spanned > 0 then
            [ tr [ class "gathers" ] (title :: totals) ]

          else
            [ tr [ class "gathers" ] [ title ], tr [ class "gathers" ] totals ]
         )
            ++ List.map (row_ layout) group.rows
        )


{-| A row that opens a table does it wherever it is clicked: the link of its
first filled cell covers it.
-}
row_ : Layout -> Row -> Html msg
row_ layout row =
    let
        cellOf column =
            Column.at column.index row |> Maybe.withDefault Blank

        linked =
            List.filter (cellOf >> (/=) Blank) layout.columns |> List.head |> Maybe.map .index
    in
    tr [ classList [ ( "opens", row.opens /= Nothing ) ] ]
        (withUnit layout
            (td [ class "kept is-hidden-mobile" ] [ span [ class "unit ml-0" ] [ text (Column.unitOf row |> Maybe.map .name |> Maybe.withDefault "") ] ])
            (\column ->
                let
                    ( kind, said ) =
                        view layout column row (cellOf column)
                in
                td [ class kind, headed column ]
                    (case row.opens of
                        Just opened ->
                            if linked == Just column.index then
                                [ a [ href (opening opened) ] said ]

                            else
                                said

                        Nothing ->
                            said
                    )
            )
        )


{-| The heading of a cell, said beside it on a phone, where each row is a card.
-}
headed : Column -> Html.Attribute msg
headed column =
    Attr.attribute "data-heading" (column.name ++ (column.unit |> Maybe.map (.name >> (++) ", ") |> Maybe.withDefault ""))


{-| A cell, and the class of the place it stands in.
-}
view : Layout -> Column -> Row -> Cell -> ( String, List (Html msg) )
view layout column row cell =
    case cell of
        Counts total ->
            ( "counted", [ counted (unitPlace layout (Column.isUnitTold column row total)) column total ] )

        Stands status ->
            ( "kept"
            , [ span
                    [ class
                        (case status of
                            Proposed ->
                                "tag is-warning"

                            Validated ->
                                "tag is-success is-light"

                            Cancelled ->
                                "tag is-danger is-light"

                            Auto ->
                                "tag is-info is-light"
                        )
                    ]
                    [ text (Arrange.words cell) ]
              ]
            )

        Blank ->
            ( "", [] )

        OnDay _ ->
            ( "kept", [ text (Arrange.words cell) ] )

        InMonth _ ->
            ( "kept", [ text (Arrange.words cell) ] )

        Names _ ->
            ( "", [ text (Arrange.words cell) ] )


{-| The totals of a group, one under the other when they are of several
units. Without any the cell is left empty: a phone does not show it.
-}
stacked : Layout -> Column -> Gathered -> List (Html msg)
stacked layout column group =
    case totalsOf column group of
        [] ->
            []

        totals ->
            [ div [] (List.map (\total -> div [] [ counted (unitPlace layout (column.unit /= Nothing)) column total ]) totals) ]


{-| Where the unit of an amount is written: beside it, beside it on a phone
only, where the column of the units is not shown, or elsewhere in the table.
-}
type UnitPlace
    = Beside
    | BesideOnPhone
    | Elsewhere


unitPlace : Layout -> Bool -> UnitPlace
unitPlace layout told =
    if layout.unitApart then
        BesideOnPhone

    else if told then
        Elsewhere

    else
        Beside


{-| An amount: below zero it stands out, at zero it steps back.
-}
counted : UnitPlace -> Column -> Total -> Html msg
counted place column total =
    let
        unit more =
            [ span [ class ("unit" ++ more) ] [ text total.unit.name ] ]
    in
    span [ classList [ ( "has-text-danger", total.amount < 0 ), ( "quiet", total.amount == 0 ) ] ]
        (text (Column.digits (Column.decimals column total.unit) total.amount)
            :: (case place of
                    Beside ->
                        unit ""

                    BesideOnPhone ->
                        unit " is-hidden-tablet"

                    Elsewhere ->
                        []
               )
        )
