module Main exposing (main)

{-| The page of the service a client works in: the tables of a journal at a
glance, and one of them read for the agent the service was started for, or
what a person has to check and to answer.
-}

import Address
import Answer exposing (Given, Step(..))
import Arrange exposing (Arrangement)
import Browser
import Browser.Navigation as Nav
import Check
import Dict exposing (Dict)
import Entry exposing (Entries)
import Html exposing (Html, a, button, div, h1, h2, input, label, li, nav, p, span, text, ul)
import Html.Attributes as Attr exposing (class, classList, href, type_, value)
import Html.Events exposing (onClick, onInput)
import Html.Keyed as Keyed
import Http
import Json.Decode as Decode exposing (Decoder)
import Look
import Sheet exposing (Listed, Sheet)
import Time
import Url exposing (Url)
import Words exposing (Words)


type Remote a
    = Loading
    | Failed Failure
    | Got a


{-| Why nothing can be shown. It is said when it is shown, in the language of
the page, but for a refusal: that one comes with its sentence.
-}
type Failure
    = Refused String
    | Unreadable String
    | Answered Int
    | NotAnAddress String
    | Late
    | Unreachable


{-| What the address asks for is read again at each move, and nothing else is
kept: a table is never shown older than its page.
-}
type alias Model =
    { key : Nav.Key
    , url : Url

    -- the languages of the browser, the preferred one first
    , browser : List String
    , tables : Remote (List Listed)
    , sheets : Dict String (Remote Sheet)
    , entries : Remote Entries

    -- whether the reader may answer them, as the service says, and what became of the last answer
    , answers : Bool
    , step : Step
    , notice : Maybe Notice
    , zone : Time.Zone
    , agent : Maybe String
    , from : Maybe From
    , arrangement : Arrangement
    , menu : Bool
    }


{-| What is left to say of an answer that did not simply pass.
-}
type Notice
    = NotYet
    | Not Failure


{-| The table whose row opened the one shown.
-}
type alias From =
    { name : String, table : String }


type Msg
    = Listed (Result Failure (List Listed))
    | Read String (Result Failure Sheet)
    | ToCheck (Result Failure Entries)
    | MayAnswer (Result Failure Bool)
    | Doubted String
    | Kept
    | Gave (List Given)
    | Taken (Result Failure Bool)
    | Closed
    | Ignored
    | Picked String
    | Searched String
    | Waited
    | Sorted Int
    | Unfolded
    | Again
    | Clicked Browser.UrlRequest
    | Moved Url


{-| What the browser says of its reader: the languages, the preferred one
first, and the clock, in minutes from UTC, with when it changed.
-}
type alias Reader =
    { languages : List String
    , clock : { offset : Int, changes : List { start : Int, offset : Int } }
    }


main : Program Reader Model Msg
main =
    Browser.application
        { init =
            \reader url key ->
                reload { key = key, url = url, browser = reader.languages, tables = Loading, sheets = Dict.empty, entries = Loading, answers = False, step = Idle, notice = Nothing, zone = Time.customZone reader.clock.offset reader.clock.changes, agent = Nothing, from = Nothing, arrangement = Arrange.asGiven, menu = False }
        , update = update
        , view = \model -> { title = titleOf model, body = [ view model ] }
        , subscriptions = \_ -> Sub.none
        , onUrlRequest = Clicked
        , onUrlChange = Moved
        }


{-| The words of the page: in the language chosen, or in that of the browser.
-}
wordsOf : Model -> Words
wordsOf model =
    Words.spoken (Maybe.withDefault [] (Maybe.map List.singleton (Address.language model.url)) ++ model.browser)


reload : Model -> ( Model, Cmd Msg )
reload model =
    let
        ( reading, read ) =
            open { model | tables = Loading, sheets = Dict.empty }
    in
    ( reading, Cmd.batch [ get "/api/tables" Sheet.listDecoder Listed, read ] )


{-| Read what the address asks for: one table, each of them at a glance, or what
is to be checked. An answer that nothing asks for any more is not kept.
-}
open : Model -> ( Model, Cmd Msg )
open model =
    let
        reading asked =
            ( { model | sheets = Dict.fromList (List.map (\one -> ( one, Loading )) asked) }
            , Cmd.batch (List.map (\one -> get one Sheet.sheetDecoder (Read one)) asked)
            )
    in
    case Address.page model.url of
        Address.Opened asked ->
            reading [ asked ]

        Address.Glance ->
            reading (List.map Tuple.second (glanced model))

        Address.Checking ->
            ( { model | entries = Loading }
            , Cmd.batch [ readToCheck, get "/api/me" (Decode.field "may_answer" Decode.bool) MayAnswer ]
            )


readToCheck : Cmd Msg
readToCheck =
    get "/api/to-check" Entry.decoder ToCheck


{-| Give the answer whose turn it is, or read the list again once all are given,
when it is still shown.
-}
follow : Model -> ( Model, Cmd Msg )
follow model =
    case model.step of
        Giving next _ ->
            ( model, put (Answer.address next) Taken )

        Reading ->
            if Address.page model.url == Address.Checking then
                ( model, readToCheck )

            else
                ( { model | step = Idle }, Cmd.none )

        Idle ->
            ( model, Cmd.none )

        Doubting _ ->
            ( model, Cmd.none )


{-| The tables read with nothing but their agent, and what to ask for each. One
that follows a contract is opened from a row of another.
-}
glanced : Model -> List ( Listed, String )
glanced model =
    alone model |> List.map (\table -> ( table, Address.table table.id model.url ))


alone : Model -> List Listed
alone model =
    got model.tables |> Maybe.withDefault [] |> List.filter (not << .needsContract)


shown : Model -> Maybe (Remote Sheet)
shown model =
    case Address.page model.url of
        Address.Opened asked ->
            Just (readOf asked model)

        Address.Glance ->
            Nothing

        Address.Checking ->
            Nothing


readOf : String -> Model -> Remote Sheet
readOf asked model =
    Dict.get asked model.sheets |> Maybe.withDefault Loading


titleOf : Model -> String
titleOf model =
    if Address.page model.url == Address.Checking then
        (wordsOf model).toCheck

    else
        shown model |> Maybe.andThen got |> Maybe.map .name |> Maybe.withDefault (wordsOf model).tables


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
            if Address.page model.url == Address.Glance then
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

        ToCheck result ->
            ( { model
                | entries = remote result
                , step =
                    case model.step of
                        Giving _ _ ->
                            model.step

                        Reading ->
                            Idle

                        Idle ->
                            Idle

                        Doubting _ ->
                            Idle
                , agent = Result.toMaybe result |> Maybe.map (Just << .name << .agent) |> Maybe.withDefault model.agent
              }
            , Cmd.none
            )

        -- a service that does not say so takes no answer: the page then only reads
        MayAnswer result ->
            ( { model | answers = Result.withDefault False result }, Cmd.none )

        Doubted item ->
            ( { model | step = Answer.unlessBusy (Doubting item) model.step }, Cmd.none )

        Kept ->
            ( { model | step = Answer.unlessBusy Idle model.step }, Cmd.none )

        -- a click that came before the page showed that answers are on their way sends none of them again
        Gave answers ->
            if Answer.busy model.step then
                ( model, Cmd.none )

            else
                follow { model | step = Answer.given answers model.step, notice = Nothing }

        Taken (Ok processed) ->
            follow
                { model
                    | step = Answer.taken model.step
                    , notice =
                        if processed then
                            model.notice

                        else
                            Just NotYet
                }

        -- those that were to follow are not given: they may need the one that was refused
        Taken (Err failure) ->
            follow { model | step = Reading, notice = Just (Not failure) }

        Closed ->
            ( { model | notice = Nothing }, Cmd.none )

        Ignored ->
            ( model, Cmd.none )

        -- the day takes the place of the one before in the history of the browser: a day typed digit by digit leaves no trail of half-written years
        Picked day ->
            ( model, Nav.replaceUrl model.key (Address.onDay day model.url) )

        Searched search ->
            let
                arrangement =
                    model.arrangement
            in
            ( { model | arrangement = { arrangement | search = search } }, Cmd.none )

        Waited ->
            let
                arrangement =
                    model.arrangement
            in
            ( { model | arrangement = { arrangement | waiting = not arrangement.waiting } }, Cmd.none )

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
            let
                arrangement =
                    model.arrangement
            in
            if url.fragment /= model.url.fragment then
                open { model | url = url, from = origin url model, arrangement = Arrange.asGiven, menu = False }

            else if Address.language url /= Address.language model.url then
                -- the same table in other words: those that were searched may not be in it any more
                open { model | url = url, arrangement = { arrangement | search = "" }, menu = False }

            else
                -- another day of the same table: its reader keeps on looking for the same thing
                open { model | url = url }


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


remote : Result Failure a -> Remote a
remote result =
    case result of
        Ok a ->
            Got a

        Err failure ->
            Failed failure


get : String -> Decoder a -> (Result Failure a -> Msg) -> Cmd Msg
get url decoder toMsg =
    Http.get
        { url = url
        , expect = expect (\_ body -> Decode.decodeString decoder body |> Result.mapError (Decode.errorToString >> Unreadable)) toMsg
        }


{-| Send an answer, and say whether the engine confirmed it: it may have taken
it only.
-}
put : String -> (Result Failure Bool -> Msg) -> Cmd Msg
put url toMsg =
    Http.request
        { method = "PUT"
        , headers = []
        , url = url
        , body = Http.emptyBody
        , expect = expect (\meta _ -> Ok (meta.statusCode /= 202)) toMsg
        , timeout = Nothing
        , tracker = Nothing
        }


{-| Read what the service answers, and keep the sentence of its refusal.
-}
expect : (Http.Metadata -> String -> Result Failure a) -> (Result Failure a -> Msg) -> Http.Expect Msg
expect answered toMsg =
    Http.expectStringResponse toMsg
        (\response ->
            case response of
                Http.GoodStatus_ meta body ->
                    answered meta body

                Http.BadStatus_ meta body ->
                    Err (Decode.decodeString Sheet.errorDecoder body |> Result.map Refused |> Result.withDefault (Answered meta.statusCode))

                Http.BadUrl_ bad ->
                    Err (NotAnAddress bad)

                Http.Timeout_ ->
                    Err Late

                Http.NetworkError_ ->
                    Err Unreachable
        )


why : Words -> Failure -> String
why words failure =
    case failure of
        Refused sentence ->
            sentence

        Unreadable details ->
            words.unreadable details

        Answered status ->
            words.answered status

        NotAnAddress address ->
            words.notAnAddress address

        Late ->
            words.late

        Unreachable ->
            words.unreachable


view : Model -> Html Msg
view model =
    let
        words =
            wordsOf model
    in
    div [ class "panes", Attr.lang words.code ]
        [ viewMenu words model
        , -- a page of its own per address, so that each one opens at its top
          Keyed.node "main"
            []
            [ ( Maybe.withDefault "" model.url.fragment
              , div []
                    (case Address.page model.url of
                        Address.Glance ->
                            viewGlance words model

                        Address.Checking ->
                            viewToCheck words model

                        Address.Opened asked ->
                            viewOpened words model (readOf asked model)
                    )
              )
            ]
        ]


viewMenu : Words -> Model -> Html Msg
viewMenu words model =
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
    nav [ class "menu", Attr.attribute "aria-label" words.tables ]
        [ div [ class "is-flex is-align-items-center is-justify-content-space-between" ]
            [ p [ class "has-text-weight-bold px-3" ] [ text (Maybe.withDefault words.tables model.agent) ]
            , button [ class "button is-small is-hidden-tablet", type_ "button", onClick Unfolded, Attr.attribute "aria-expanded" (Look.boolean model.menu) ] [ text words.menu ]
            ]
        , ul [ class "menu-list mt-4", classList [ ( "is-hidden-mobile", not model.menu ) ] ]
            (entry "#" words.glance :: entry ("#" ++ Address.toCheck) words.toCheck :: List.map (\table -> entry ("#" ++ table.id) table.name) (alone model))
        , p [ class "is-size-7 px-3 mt-5", classList [ ( "is-hidden-mobile", not model.menu ) ] ]
            (List.filter (.code >> (/=) words.code) Words.all
                |> List.map (\other -> a [ href (Address.speaking other.code model.url), Attr.lang other.code ] [ text other.ownName ])
            )
        ]


viewGlance : Words -> Model -> List (Html Msg)
viewGlance words model =
    div [ class "bar mb-5" ] [ h1 [ class "title is-4 mb-0 grows" ] [ text words.glance ], viewDay words (Address.asOf model.url) ]
        :: (case model.tables of
                Loading ->
                    [ Look.waiting words ]

                Failed failure ->
                    [ viewFailure words failure ]

                Got [] ->
                    [ p [] [ text words.noTable ] ]

                Got tables ->
                    if List.all .needsContract tables then
                        [ p [] [ text words.onlyPerContract ] ]

                    else
                        [ div [ class "tiles" ]
                            (List.map
                                (\( table, asked ) ->
                                    a [ class "box mb-0", href ("#" ++ table.id) ]
                                        [ h2 [ class "title is-6 mb-3" ] [ text table.name ]
                                        , case readOf asked model of
                                            Loading ->
                                                Look.waiting words

                                            Failed failure ->
                                                p [ class "has-text-danger is-size-7" ] [ text (why words failure) ]

                                            Got sheet ->
                                                Look.glance words sheet
                                        ]
                                )
                                (glanced model)
                            )
                        ]
           )


{-| What is to be checked is what it is now: a status has no day.
-}
viewToCheck : Words -> Model -> List (Html Msg)
viewToCheck words model =
    h1 [ class "title is-4 mb-4" ] [ text words.toCheck ]
        :: (case model.notice of
                Just NotYet ->
                    viewNotice words "is-warning" words.notYet

                Just (Not failure) ->
                    viewNotice words "is-danger" (why words failure)

                Nothing ->
                    text ""
           )
        :: (case model.entries of
                Loading ->
                    [ Look.waiting words ]

                Failed failure ->
                    [ viewFailure words failure ]

                Got entries ->
                    Check.view words
                        model.zone
                        (if model.answers then
                            Just { step = model.step, doubt = Doubted, keep = Kept, give = Gave, ignore = Ignored }

                         else
                            Nothing
                        )
                        entries
           )


{-| It stays until it is closed or another answer is given: its reader may have
left the list before the answer came.
-}
viewNotice : Words -> String -> String -> Html Msg
viewNotice words look said =
    div [ class ("message notice " ++ look), Attr.attribute "role" "alert" ]
        [ div [ class "message-body" ]
            [ button [ type_ "button", class "delete is-pulled-right ml-3", Attr.attribute "aria-label" words.close, onClick Closed ] []
            , text said
            ]
        ]


viewOpened : Words -> Model -> Remote Sheet -> List (Html Msg)
viewOpened words model state =
    let
        listed =
            named words model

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
            nav [ class "breadcrumb is-small mb-2", Attr.attribute "aria-label" words.breadcrumb ]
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
        , viewDay words (Address.asOf model.url)
        ]
    ]
        ++ (case state of
                Loading ->
                    [ Look.waiting words ]

                Failed failure ->
                    [ viewFailure words failure ]

                Got sheet ->
                    [ Look.problems words sheet.problems
                    , if List.isEmpty sheet.groups then
                        p [ class "quiet" ] [ text words.noRow ]

                      else
                        Look.table words { search = Searched, wait = Waited, sort = Sorted } model.arrangement sheet
                    ]
           )


{-| The name the list gives the table of the address.
-}
named : Words -> Model -> String
named words model =
    case model.tables of
        Got tables ->
            List.filter (\table -> Just table.id == Maybe.andThen (String.split "/" >> List.head) model.url.fragment) tables
                |> List.head
                |> Maybe.map .name
                |> Maybe.withDefault words.table

        Loading ->
            ""

        Failed _ ->
            words.table


viewFailure : Words -> Failure -> Html Msg
viewFailure words failure =
    div [ class "message is-danger" ]
        [ div [ class "message-body" ]
            [ p [ class "mb-3" ] [ text (why words failure) ]
            , button [ class "button is-small", type_ "button", onClick Again ] [ text words.tryAgain ]
            ]
        ]


{-| The day the tables are read as of: none is today.
-}
viewDay : Words -> Maybe String -> Html Msg
viewDay words day =
    div [ class "field has-addons mb-0" ]
        [ div [ class "control" ] [ label [ class "button is-static is-small", Attr.for "day" ] [ text words.asOf ] ]
        , div [ class "control" ]
            [ input
                [ class "input is-small"
                , classList [ ( "is-warning", day /= Nothing ) ]
                , type_ "date"
                , Attr.id "day"
                , Attr.title words.asOfHint
                , value (Maybe.withDefault "" day)
                , Html.Events.on "change" (Decode.map Picked Html.Events.targetValue)
                ]
                []
            ]
        , div [ class "control" ]
            [ button [ class "button is-small", type_ "button", Attr.disabled (day == Nothing), onClick (Picked "") ] [ text words.today ] ]
        ]
