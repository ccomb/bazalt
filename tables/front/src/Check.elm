module Check exposing (view)

{-| How the entries to check look: a box per contract, with who entered it and
when, then what each entry says in the words of the journal, and the buttons
of a yes and a no for who may answer.
-}

import Answer exposing (Answer(..), Given, Step(..))
import Column
import Entry exposing (Entries, Entry, Gathered, Moves, What(..))
import Html exposing (Attribute, Html, button, div, h2, li, p, span, text, ul)
import Html.Attributes as Attr exposing (class, classList, type_)
import Html.Events as Events
import Json.Decode as Decode
import Look
import Sheet exposing (Ref)
import Time
import Words exposing (Words)


{-| Where the answers stand, and what the buttons do.
-}
type alias Answers msg =
    { step : Step
    , doubt : String -> msg
    , keep : msg
    , give : List Given -> msg

    -- what changes nothing
    , ignore : msg
    }


{-| Without answers, the page only reads.
-}
view : Words -> Time.Zone -> Maybe (Answers msg) -> Entries -> List (Html msg)
view words zone answers entries =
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
        div [ class "tags mb-3", Attr.attribute "role" "status" ] [ many waiting words.waiting waitingLook, many counting words.counting countingLook ]
    ]
        ++ List.map (box words zone answers) (Entry.gathered entries.items)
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
box : Words -> Time.Zone -> Maybe (Answers msg) -> Gathered -> Html msg
box words zone answers group =
    let
        name =
            if List.isEmpty group.contracts then
                words.noContract

            else
                String.join ", " (List.map .name group.contracts)

        entered =
            List.map (enteredAs words zone) group.items

        shared =
            List.head entered |> Maybe.andThen (\first -> onlyIf (List.all ((==) first) entered) first)
    in
    div [ class "box mb-4" ]
        [ div [ class "bar mb-2" ]
            [ h2 [ class "title is-6 mb-0 grows" ] [ text name ]
            , Maybe.map (stands words) shared |> Maybe.withDefault (text "")
            , case ( answers, group.items ) of
                ( Just given, _ :: _ :: _ ) ->
                    press given "is-small" ( words.approveAll, name ) False (given.give (List.map (\entry -> ( Yes, entry.id )) group.items))

                _ ->
                    text ""
            ]
        , ul [] (List.map2 (\entry said -> line words answers entry (onlyIf (shared == Nothing) said)) group.items entered)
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


line : Words -> Maybe (Answers msg) -> Entry -> Maybe Entered -> Html msg
line words answers entry entered =
    let
        ( name, more ) =
            headline words entry
    in
    li [ class "entry" ]
        [ div [ class "grows" ]
            [ span [ class "is-inline-block has-text-weight-medium mr-2" ] [ text name ]
            , span [ class "is-inline-block quiet" ] [ text more ]
            , case Entry.moves entry of
                Just moves ->
                    div [ class "is-size-7" ] [ text (moves.provider.name ++ " → " ++ moves.receiver.name) ]

                Nothing ->
                    text ""
            , Maybe.map (stands words) entered |> Maybe.withDefault (text "")
            , case ( answers, entry.heldBy ) of
                ( Just _, _ :: _ ) ->
                    div [ class "is-size-7 quiet" ] [ text (words.refuseFirst (List.map (summary words) entry.heldBy)) ]

                _ ->
                    text ""
            ]
        , Entry.moves entry |> Maybe.map (amount words) |> Maybe.withDefault (text "")
        , Maybe.map (buttons words entry) answers |> Maybe.withDefault (text "")
        ]


{-| A yes, and a no that is asked for twice. An item that something holds has no
button for a no: the engine would refuse it.
-}
buttons : Words -> Entry -> Answers msg -> Html msg
buttons words entry answers =
    let
        name =
            String.join ", " (summary words entry :: List.map .name entry.contracts)

        onItsWay answer =
            case answers.step of
                Giving now _ ->
                    now == ( answer, entry.id )

                Idle ->
                    False

                Doubting _ ->
                    False

                Reading ->
                    False
    in
    div [ class "buttons are-small answers" ]
        (if answers.step == Doubting entry.id then
            [ press answers "is-danger" ( sure words entry, name ) False (answers.give [ ( No, entry.id ) ])
            , press answers "" ( words.keep, name ) False answers.keep
            ]

         else
            press answers "is-primary is-light" ( words.approve, name ) (onItsWay Yes) (answers.give [ ( Yes, entry.id ) ])
                :: (if List.isEmpty entry.heldBy then
                        [ press answers "" ( words.refuse, name ) (onItsWay No) (answers.doubt entry.id) ]

                    else
                        []
                   )
        )


{-| What a no does, said before it is given: that to a contract takes its
commitments with it.
-}
sure : Words -> Entry -> String
sure words entry =
    case entry.what of
        Agreed ->
            words.refuseContract

        Happened _ ->
            words.refuseSurely

        Promised _ ->
            words.refuseSurely


{-| A button that says what it is about to who does not see where it stands.
While answers are on their way it does nothing, and it stays where the keyboard
is: a button that is disabled loses it.
-}
press : Answers msg -> String -> ( String, String ) -> Bool -> msg -> Html msg
press answers look ( said, about ) loading msg =
    button
        ([ type_ "button", class ("button " ++ look), classList [ ( "is-loading", loading ) ], Attr.attribute "aria-label" (said ++ ", " ++ about), onHeldKey answers.ignore ]
            ++ (if Answer.busy answers.step then
                    [ Attr.attribute "aria-disabled" "true" ]

                else
                    [ onSingleClick msg ]
               )
        )
        [ text said ]


{-| Enter held down presses the button again and again, and the button then
belongs to the next entry: only the first press counts. Any other key held
down, such as the one that goes from button to button, does what it does.
-}
onHeldKey : msg -> Attribute msg
onHeldKey ignore =
    Events.preventDefaultOn "keydown"
        (Decode.map2 Tuple.pair (Decode.field "key" Decode.string) (Decode.field "repeat" Decode.bool)
            |> Decode.andThen
                (\pressed ->
                    if pressed == ( "Enter", True ) then
                        Decode.succeed ( ignore, True )

                    else
                        Decode.fail "a key that answers nothing again"
                )
        )


{-| The second click of a double click falls on what took the place of the
first: the next entry, or the confirmation of a no. It answers nothing. A key
counts as no click at all.
-}
onSingleClick : msg -> Attribute msg
onSingleClick msg =
    Events.on "click"
        (Decode.field "detail" Decode.int
            |> Decode.andThen
                (\clicks ->
                    if clicks > 1 then
                        Decode.fail "the end of a double click"

                    else
                        Decode.succeed msg
                )
        )


{-| What an entry is, then when it happened or is due. A contract has no day of
its own: the name of its type says what it holds to.
-}
headline : Words -> { a | what : What, type_ : Ref } -> ( String, String )
headline words entry =
    case entry.what of
        Happened moves ->
            ( entry.type_.name, words.happened moves.day )

        Promised moves ->
            ( entry.type_.name, words.due moves.day )

        Agreed ->
            ( words.contract, entry.type_.name )


{-| An entry in one line, told apart from those of its type by its day and its
amount.
-}
summary : Words -> { a | what : What, type_ : Ref } -> String
summary words entry =
    let
        ( what, when ) =
            headline words entry

        moved moves =
            Maybe.map (\quantity -> ", " ++ Column.digits words.mark 0 quantity ++ " " ++ moves.unit.name) moves.quantity
    in
    what ++ " " ++ when ++ (Entry.moves entry |> Maybe.andThen moved |> Maybe.withDefault "")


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
