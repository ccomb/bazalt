module Main exposing (main)

{-| The page of the reading service: the tables of a journal at a glance, and
one of them read for the agent the service was started for.
-}

import Address
import Arrange exposing (Arrangement)
import Browser
import Browser.Navigation as Nav
import Dict exposing (Dict)
import Html exposing (Html, a, button, div, h1, h2, input, label, li, nav, p, span, text, ul)
import Html.Attributes as Attr exposing (class, classList, href, type_, value)
import Html.Events exposing (onClick, onInput)
import Html.Keyed as Keyed
import Http
import Json.Decode as Decode exposing (Decoder)
import Look
import Sheet exposing (Listed, Sheet)
import Url exposing (Url)


type Remote a
    = Loading
    | Failed String
    | Got a


{-| What the address asks for is read again at each move, and nothing else is
kept: a table is never shown older than its page.
-}
type alias Model =
    { key : Nav.Key
    , url : Url
    , tables : Remote (List Listed)
    , sheets : Dict String (Remote Sheet)
    , agent : Maybe String
    , from : Maybe From
    , arrangement : Arrangement
    , menu : Bool
    }


{-| The table whose row opened the one shown.
-}
type alias From =
    { name : String, table : String }


type Msg
    = Listed (Result String (List Listed))
    | Read String (Result String Sheet)
    | Picked String
    | Searched String
    | Sorted Int
    | Unfolded
    | Again
    | Clicked Browser.UrlRequest
    | Moved Url


main : Program () Model Msg
main =
    Browser.application
        { init = \_ url key -> reload { key = key, url = url, tables = Loading, sheets = Dict.empty, agent = Nothing, from = Nothing, arrangement = Arrange.asGiven, menu = False }
        , update = update
        , view = \model -> { title = titleOf model, body = [ view model ] }
        , subscriptions = \_ -> Sub.none
        , onUrlRequest = Clicked
        , onUrlChange = Moved
        }


reload : Model -> ( Model, Cmd Msg )
reload model =
    let
        ( reading, read ) =
            open { model | tables = Loading, sheets = Dict.empty }
    in
    ( reading, Cmd.batch [ get "/api/tables" Sheet.listDecoder Listed, read ] )


{-| Read what the address asks for: one table, or each of them at a glance. An
answer that nothing asks for any more is not kept.
-}
open : Model -> ( Model, Cmd Msg )
open model =
    let
        asked =
            case Address.reading model.url of
                Just one ->
                    [ one ]

                Nothing ->
                    glanced model |> List.map Tuple.second
    in
    ( { model | sheets = Dict.fromList (List.map (\one -> ( one, Loading )) asked) }
    , Cmd.batch (List.map (\one -> get one Sheet.sheetDecoder (Read one)) asked)
    )


{-| The tables read with nothing but their agent, and what to ask for each. One
that follows a contract is opened from a row of another.
-}
glanced : Model -> List ( Listed, String )
glanced model =
    let
        url =
            model.url
    in
    alone model |> List.filterMap (\table -> Address.reading { url | fragment = Just table.id } |> Maybe.map (Tuple.pair table))


alone : Model -> List Listed
alone model =
    got model.tables |> Maybe.withDefault [] |> List.filter (not << .needsContract)


shown : Model -> Maybe (Remote Sheet)
shown model =
    Address.reading model.url |> Maybe.map (\asked -> Dict.get asked model.sheets |> Maybe.withDefault Loading)


titleOf : Model -> String
titleOf model =
    shown model |> Maybe.andThen got |> Maybe.map .name |> Maybe.withDefault "Tables"


got : Remote a -> Maybe a
got state =
    case state of
        Got a ->
            Just a

        Loading ->
            Nothing

        Failed _ ->
            Nothing


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Listed result ->
            let
                listed =
                    { model | tables = remote result }
            in
            -- the glance waits for the list, a table named by the address does not
            if Address.reading model.url == Nothing then
                open listed

            else
                ( listed, Cmd.none )

        Read asked result ->
            ( { model
                | sheets = Dict.update asked (Maybe.map (always (remote result))) model.sheets
                , agent = Result.toMaybe result |> Maybe.map (Just << .name << .agent) |> Maybe.withDefault model.agent
              }
            , Cmd.none
            )

        -- the day takes the place of the one before in the history of the browser: a day typed digit by digit leaves no trail of half-written years
        Picked day ->
            ( model, Nav.replaceUrl model.key (Address.onDay day model.url) )

        Searched search ->
            let
                arrangement =
                    model.arrangement
            in
            ( { model | arrangement = { arrangement | search = search } }, Cmd.none )

        Sorted column ->
            ( { model | arrangement = Arrange.sortedBy column model.arrangement }, Cmd.none )

        Unfolded ->
            ( { model | menu = not model.menu }, Cmd.none )

        Again ->
            reload model

        Clicked (Browser.Internal url) ->
            ( model, Nav.pushUrl model.key (Url.toString url) )

        Clicked (Browser.External href) ->
            ( model, Nav.load href )

        Moved url ->
            if url.fragment == model.url.fragment then
                -- another day of the same table: its reader keeps on looking for the same thing
                open { model | url = url }

            else
                open { model | url = url, from = origin url model, arrangement = Arrange.asGiven, menu = False }


{-| The table shown until now, when one of its rows opens what the address names.
-}
origin : Url -> Model -> Maybe From
origin url model =
    let
        opened row =
            row.opens /= Nothing && Maybe.map Look.opening row.opens == Maybe.map ((++) "#") url.fragment

        from table sheet =
            if List.any opened (List.concatMap .rows sheet.groups) then
                Just { name = sheet.name, table = table }

            else
                Nothing
    in
    Maybe.map2 from model.url.fragment (Maybe.andThen got (shown model)) |> Maybe.andThen identity


remote : Result String a -> Remote a
remote result =
    case result of
        Ok a ->
            Got a

        Err why ->
            Failed why


{-| Ask the reading service, and keep the sentence of its refusal.
-}
get : String -> Decoder a -> (Result String a -> Msg) -> Cmd Msg
get url decoder toMsg =
    Http.get
        { url = url
        , expect =
            Http.expectStringResponse toMsg
                (\response ->
                    case response of
                        Http.GoodStatus_ _ body ->
                            Decode.decodeString decoder body |> Result.mapError (\e -> "The answer of the reading service cannot be read. " ++ Decode.errorToString e)

                        Http.BadStatus_ meta body ->
                            Err (Decode.decodeString Sheet.errorDecoder body |> Result.withDefault ("The reading service answered with the status " ++ String.fromInt meta.statusCode ++ "."))

                        Http.BadUrl_ bad ->
                            Err ("This address cannot be asked for: " ++ bad)

                        Http.Timeout_ ->
                            Err "The reading service did not answer in time."

                        Http.NetworkError_ ->
                            Err "The reading service cannot be reached."
                )
        }


view : Model -> Html Msg
view model =
    div [ class "panes" ]
        [ viewMenu model
        , -- a page of its own per address, so that each one opens at its top
          Keyed.node "main"
            []
            [ ( Maybe.withDefault "" model.url.fragment
              , div []
                    (case shown model of
                        Nothing ->
                            viewGlance model

                        Just state ->
                            viewOpened model state
                    )
              )
            ]
        ]


viewMenu : Model -> Html Msg
viewMenu model =
    let
        entry address name =
            li []
                [ a
                    (href address
                        :: (if Maybe.withDefault "" model.url.fragment == String.dropLeft 1 address then
                                [ class "is-active", Attr.attribute "aria-current" "page" ]

                            else
                                []
                           )
                    )
                    [ text name ]
                ]
    in
    nav [ class "menu", Attr.attribute "aria-label" "Tables" ]
        [ div [ class "is-flex is-align-items-center is-justify-content-space-between" ]
            [ p [ class "has-text-weight-bold px-3" ] [ text (Maybe.withDefault "Tables" model.agent) ]
            , button [ class "button is-small is-hidden-tablet", type_ "button", onClick Unfolded, Attr.attribute "aria-expanded" (Look.boolean model.menu) ] [ text "Menu" ]
            ]
        , ul [ class "menu-list mt-4", classList [ ( "is-hidden-mobile", not model.menu ) ] ]
            (entry "#" "At a glance" :: List.map (\table -> entry ("#" ++ table.id) table.name) (alone model))
        ]


viewGlance : Model -> List (Html Msg)
viewGlance model =
    div [ class "bar mb-5" ] [ h1 [ class "title is-4 mb-0 grows" ] [ text "At a glance" ], viewDay (Address.asOf model.url) ]
        :: (case model.tables of
                Loading ->
                    [ Look.waiting ]

                Failed why ->
                    [ viewFailure why ]

                Got [] ->
                    [ p [] [ text "The journal holds no table." ] ]

                Got tables ->
                    if List.all .needsContract tables then
                        [ p [] [ text "Every table of this journal follows one contract, and none lists the contracts to open it from." ] ]

                    else
                        [ div [ class "tiles" ]
                            (List.map
                                (\( table, asked ) ->
                                    a [ class "box mb-0", href ("#" ++ table.id) ]
                                        [ h2 [ class "title is-6 mb-3" ] [ text table.name ]
                                        , case Dict.get asked model.sheets |> Maybe.withDefault Loading of
                                            Loading ->
                                                Look.waiting

                                            Failed why ->
                                                p [ class "has-text-danger is-size-7" ] [ text why ]

                                            Got sheet ->
                                                Look.glance sheet
                                        ]
                                )
                                (glanced model)
                            )
                        ]
           )


viewOpened : Model -> Remote Sheet -> List (Html Msg)
viewOpened model state =
    let
        listed =
            named model

        -- the contract a table follows is what the page is about
        ( title, kind ) =
            case state of
                Got sheet ->
                    ( sheet.with |> Maybe.map .name |> Maybe.withDefault sheet.name, Maybe.map (always sheet.name) sheet.with )

                Loading ->
                    ( listed, Nothing )

                Failed _ ->
                    ( listed, Nothing )
    in
    [ case model.from of
        Just from ->
            nav [ class "breadcrumb is-small mb-2", Attr.attribute "aria-label" "breadcrumb" ]
                [ ul []
                    [ li [] [ a [ href ("#" ++ from.table) ] [ text from.name ] ]
                    , li [] [ span [ class "px-3", Attr.attribute "aria-current" "page" ] [ text title ] ]
                    ]
                ]

        Nothing ->
            text ""
    , div [ class "bar mb-4" ]
        [ div [ class "grows" ]
            [ h1 [ class "title is-4 mb-0" ] [ text title ]
            , kind |> Maybe.map (\name -> p [ class "quiet" ] [ text name ]) |> Maybe.withDefault (text "")
            ]
        , viewDay (Address.asOf model.url)
        ]
    ]
        ++ (case state of
                Loading ->
                    [ Look.waiting ]

                Failed why ->
                    [ viewFailure why ]

                Got sheet ->
                    [ Look.problems sheet.problems
                    , if List.isEmpty sheet.groups then
                        p [ class "quiet" ] [ text "This table keeps no row." ]

                      else
                        Look.table { search = Searched, sort = Sorted } model.arrangement sheet
                    ]
           )


{-| The name the list gives the table of the address.
-}
named : Model -> String
named model =
    case model.tables of
        Got tables ->
            List.filter (\table -> Just table.id == Maybe.andThen (String.split "/" >> List.head) model.url.fragment) tables
                |> List.head
                |> Maybe.map .name
                |> Maybe.withDefault "Table"

        Loading ->
            ""

        Failed _ ->
            "Table"


viewFailure : String -> Html Msg
viewFailure why =
    div [ class "message is-danger" ]
        [ div [ class "message-body" ]
            [ p [ class "mb-3" ] [ text why ]
            , button [ class "button is-small", type_ "button", onClick Again ] [ text "Try again" ]
            ]
        ]


{-| The day the tables are read as of: none is today.
-}
viewDay : Maybe String -> Html Msg
viewDay day =
    div [ class "field has-addons mb-0" ]
        [ div [ class "control" ] [ label [ class "button is-static is-small", Attr.for "day" ] [ text "As of" ] ]
        , div [ class "control" ]
            [ input
                [ class "input is-small"
                , classList [ ( "is-warning", day /= Nothing ) ]
                , type_ "date"
                , Attr.id "day"
                , Attr.title "The day the tables are read as of"
                , value (Maybe.withDefault "" day)
                , Html.Events.on "change" (Decode.map Picked Html.Events.targetValue)
                ]
                []
            ]
        , div [ class "control" ]
            [ button [ class "button is-small", type_ "button", Attr.disabled (day == Nothing), onClick (Picked "") ] [ text "Today" ] ]
        ]
