module Main exposing (main)

{-| The page of the reading service: the tables of a journal, and one of them
read for the agent the service was started for.
-}

import Address
import Browser
import Browser.Navigation as Nav
import Element exposing (Element, column, el, fill, link, padding, paddingXY, paragraph, rgb255, row, spacing, text, width)
import Element.Background as Background
import Element.Border as Border
import Element.Font as Font
import Html
import Html.Attributes
import Html.Events
import Http
import Json.Decode as Decode exposing (Decoder)
import Sheet exposing (Cell(..), Gathered, Listed, Row, Sheet, Total)
import Url exposing (Url)


type Remote a
    = Loading
    | Failed String
    | Got a


type alias Model =
    { key : Nav.Key
    , url : Url
    , tables : Remote (List Listed)
    , sheet : Maybe ( String, Remote Sheet )
    }


type Msg
    = Listed (Result String (List Listed))
    | Read String (Result String Sheet)
    | Picked String
    | Clicked Browser.UrlRequest
    | Moved Url


main : Program () Model Msg
main =
    Browser.application
        { init = \_ url key -> open url { key = key, url = url, tables = Loading, sheet = Nothing } |> Tuple.mapSecond (\read -> Cmd.batch [ get "/api/tables" Sheet.listDecoder Listed, read ])
        , update = update
        , view = \model -> { title = "Tables", body = [ Element.layout [ padding 20, Font.size 16 ] (view model) ] }
        , subscriptions = \_ -> Sub.none
        , onUrlRequest = Clicked
        , onUrlChange = Moved
        }


{-| The table the address names is read, as of the day the address says. What
is asked for names the reading: an answer is shown only for the last one.
-}
open : Url -> Model -> ( Model, Cmd Msg )
open url model =
    case Address.reading url of
        Just asked ->
            ( { model | url = url, sheet = Just ( asked, Loading ) }, get asked Sheet.sheetDecoder (Read asked) )

        Nothing ->
            ( { model | url = url, sheet = Nothing }, Cmd.none )


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Listed result ->
            ( { model | tables = remote result }, Cmd.none )

        -- an answer that comes after the reader moved on to another table, or to another day, is not shown
        Read asked result ->
            ( if Maybe.map Tuple.first model.sheet == Just asked then
                { model | sheet = Just ( asked, remote result ) }

              else
                model
            , Cmd.none
            )

        -- the day takes the place of the one before in the history of the browser: a day typed digit by digit leaves no trail of half-written years
        Picked day ->
            ( model, Nav.replaceUrl model.key (Address.onDay day model.url) )

        Clicked (Browser.Internal url) ->
            ( model, Nav.pushUrl model.key (Url.toString url) )

        Clicked (Browser.External href) ->
            ( model, Nav.load href )

        Moved url ->
            open url model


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


view : Model -> Element Msg
view model =
    row [ spacing 40, width fill ]
        [ column [ Element.alignTop, spacing 20 ] [ viewDay (Address.asOf model.url), remotely viewList model.tables ]
        , el [ Element.alignTop, width fill ] (Maybe.withDefault Element.none (Maybe.map (Tuple.second >> remotely (viewSheet (Address.asOf model.url))) model.sheet))
        ]


remotely : (a -> Element Msg) -> Remote a -> Element Msg
remotely shown state =
    case state of
        Loading ->
            text "…"

        Failed why ->
            paragraph [ Font.color (rgb255 170 0 0) ] [ text why ]

        Got a ->
            shown a


{-| The day the tables are read as of: none is today.
-}
viewDay : Maybe String -> Element Msg
viewDay day =
    row [ spacing 10 ]
        [ text "As of"
        , el [] <|
            Element.html
                (Html.input
                    [ Html.Attributes.type_ "date"
                    , Html.Attributes.attribute "aria-label" "The day the tables are read as of"
                    , Html.Attributes.value (Maybe.withDefault "" day)
                    , Html.Events.on "change" (Decode.map Picked Html.Events.targetValue)
                    ]
                    []
                )
        ]


viewList : List Listed -> Element Msg
viewList tables =
    if List.isEmpty tables then
        text "The journal holds no table."

    else
        column [ spacing 10 ]
            (List.map
                (\t ->
                    -- a table that follows the contract given when it is read is opened from a row of another table
                    if t.needsContract then
                        text t.name

                    else
                        link [ Font.underline ] { url = "#" ++ t.id, label = text t.name }
                )
                tables
            )


{-| One line of the table shown: what gathers a group, a row, or the totals of a group.
-}
type Line
    = Gathers Cell
    | Line Row
    | Totals (List (List Total))


viewSheet : Maybe String -> Sheet -> Element Msg
viewSheet day sheet =
    column [ spacing 15, width fill ]
        [ el [ Font.size 24, Font.bold ] (text sheet.name)
        , text (sheet.agent.name ++ (day |> Maybe.map (\on -> ", as of " ++ on) |> Maybe.withDefault ""))
        , if List.isEmpty sheet.groups then
            text "This table keeps no row."

          else
            Element.table [ Border.widthEach { bottom = 1, top = 0, left = 0, right = 0 } ]
                { data = List.concatMap lines sheet.groups
                , columns = List.indexedMap viewColumn sheet.headings
                }
        , column [ spacing 5, Font.color (rgb255 170 0 0) ] (List.map (\problem -> paragraph [] [ text problem ]) sheet.problems)
        ]


lines : Gathered -> List Line
lines group =
    (group.by |> Maybe.map (Gathers >> List.singleton) |> Maybe.withDefault [])
        ++ List.map Line group.rows
        ++ (if List.all List.isEmpty group.totals then
                []

            else
                [ Totals group.totals ]
           )


viewColumn : Int -> String -> Element.Column Line Msg
viewColumn index heading =
    { header = el [ Font.bold, paddingXY 10 6, Border.widthEach { bottom = 2, top = 0, left = 0, right = 0 } ] (text heading)
    , width = fill
    , view =
        \line ->
            case line of
                Gathers by ->
                    el [ Font.bold, paddingXY 10 6, Background.color (rgb255 235 235 235) ]
                        (if index == 0 then
                            viewCell by

                         else
                            text " "
                        )

                Line row ->
                    let
                        cell =
                            at index row.cells |> Maybe.map viewCell |> Maybe.withDefault Element.none
                    in
                    case row.opens of
                        Just opened ->
                            link [ paddingXY 10 6, Element.mouseOver [ Background.color (rgb255 245 245 220) ] ] { url = "#" ++ opened.table ++ "/" ++ opened.with, label = cell }

                        Nothing ->
                            el [ paddingXY 10 6 ] cell

                Totals totals ->
                    column [ Font.bold, paddingXY 10 6, Border.widthEach { bottom = 0, top = 1, left = 0, right = 0 } ]
                        (case at index totals |> Maybe.withDefault [] of
                            [] ->
                                [ text " " ]

                            some ->
                                List.map counted some
                        )
    }


at : Int -> List a -> Maybe a
at index =
    List.drop index >> List.head


viewCell : Cell -> Element Msg
viewCell cell =
    case cell of
        Blank ->
            Element.none

        OnDay day ->
            text day

        InMonth month ->
            text month

        Names item ->
            text item.name

        Counts total ->
            counted total

        Stands status ->
            text
                (case status of
                    Sheet.Proposed ->
                        "proposed"

                    Sheet.Validated ->
                        "validated"

                    Sheet.Cancelled ->
                        "cancelled"

                    Sheet.Auto ->
                        "auto"
                )


counted : Total -> Element Msg
counted total =
    el [ Element.alignRight ] (text (String.fromFloat total.amount ++ " " ++ total.unit.name))
