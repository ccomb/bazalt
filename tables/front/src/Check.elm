module Check exposing (view)

{-| How the entries to check look: a box per contract, with who entered it and
when, then what each entry says in the words of the journal.
-}

import Column
import Entry exposing (Entries, Entry, Gathered, Moves, What(..))
import Html exposing (Html, div, h2, li, p, span, text, ul)
import Html.Attributes exposing (class)
import Look
import Time
import Words exposing (Words)


view : Words -> Time.Zone -> Entries -> List (Html msg)
view words zone entries =
    let
        ( counting, waiting ) =
            List.partition .counts entries.items

        many kept said look =
            if List.isEmpty kept then
                text ""

            else
                span [ class ("tag " ++ look) ] [ text (said (List.length kept)) ]
    in
    [ Look.problems words entries.problems
    , if List.isEmpty entries.items then
        p [] [ text words.nothingToCheck ]

      else
        div [ class "tags mb-3" ] [ many waiting words.waiting waitingLook, many counting words.counting countingLook ]
    ]
        ++ List.map (box words zone) (Entry.gathered entries.items)
        ++ (if entries.leftOut > 0 then
                [ p [ class "quiet is-size-7" ] [ text (words.leftOut entries.leftOut) ] ]

            else
                []
           )


waitingLook : String
waitingLook =
    "is-warning"


countingLook : String
countingLook =
    "is-info is-light"


{-| The entries of one contract. Who entered them and when is said once when it
is the same for all, and on each otherwise.
-}
box : Words -> Time.Zone -> Gathered -> Html msg
box words zone group =
    let
        entered =
            List.map (enteredAs words zone) group.items

        shared =
            List.head entered |> Maybe.andThen (\first -> onlyIf (List.all ((==) first) entered) first)
    in
    div [ class "box mb-4" ]
        [ div [ class "bar mb-2" ]
            [ h2 [ class "title is-6 mb-0 grows" ]
                [ text
                    (if List.isEmpty group.contracts then
                        words.noContract

                     else
                        String.join ", " (List.map .name group.contracts)
                    )
                ]
            , Maybe.map (stands words) shared |> Maybe.withDefault (text "")
            ]
        , ul [] (List.map2 (\entry said -> line words entry (onlyIf (shared == Nothing) said)) group.items entered)
        ]


onlyIf : Bool -> a -> Maybe a
onlyIf yes a =
    if yes then
        Just a

    else
        Nothing


{-| Whether an entry counts, with who entered it and when, in words.
-}
type alias Entered =
    { counts : Bool, said : String }


enteredAs : Words -> Time.Zone -> Entry -> Entered
enteredAs words zone entry =
    { counts = entry.counts, said = words.entered (Maybe.map .name entry.by) (Entry.moment zone entry.at) }


stands : Words -> Entered -> Html msg
stands words entered =
    div [ class "is-flex is-align-items-center is-flex-wrap-wrap" ]
        [ span [ class "quiet is-size-7 mr-2" ] [ text entered.said ]
        , if entered.counts then
            span [ class ("tag " ++ countingLook) ] [ text words.counts ]

          else
            span [ class ("tag " ++ waitingLook) ] [ text words.waits ]
        ]


line : Words -> Entry -> Maybe Entered -> Html msg
line words entry entered =
    let
        ( name, more ) =
            headline words entry
    in
    li [ class "entry" ]
        [ div []
            [ span [ class "is-inline-block has-text-weight-medium mr-2" ] [ text name ]
            , span [ class "is-inline-block quiet" ] [ text more ]
            , case Entry.moves entry of
                Just moves ->
                    div [ class "is-size-7" ] [ text (moves.provider.name ++ " → " ++ moves.receiver.name) ]

                Nothing ->
                    text ""
            , Maybe.map (stands words) entered |> Maybe.withDefault (text "")
            ]
        , Entry.moves entry |> Maybe.map (amount words) |> Maybe.withDefault (text "")
        ]


{-| What an entry is, then when it happened or is due. A contract has no day of
its own: the name of its type says what it holds to.
-}
headline : Words -> Entry -> ( String, String )
headline words entry =
    case entry.what of
        Happened moves ->
            ( entry.type_.name, words.happened moves.day )

        Promised moves ->
            ( entry.type_.name, words.due moves.day )

        Agreed ->
            ( words.contract, entry.type_.name )


amount : Words -> Moves -> Html msg
amount words moves =
    div [ class "has-text-right" ]
        [ case moves.quantity of
            Just quantity ->
                span [ class "has-text-weight-medium" ] [ text (Column.digits words.mark 0 quantity) ]

            -- said above, among the problems
            Nothing ->
                span [ class "has-text-danger" ] [ text "?" ]
        , span [ class "unit" ] [ text moves.unit.name ]
        , case moves.lot of
            Just lot ->
                div [ class "is-size-7" ] [ text lot.name ]

            Nothing ->
                text ""
        ]
