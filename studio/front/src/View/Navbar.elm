module View.Navbar exposing (view)

import Configuration.Zone.View exposing (displayZone)
import Date
import Dict
import Element exposing (Element, alignBottom, alignLeft, alignTop, centerX, centerY, clip, column, el, fill, height, htmlAttribute, link, mouseOver, newTabLink, padding, paddingXY, paragraph, px, row, spacing, text, width)
import Element.Background as Background
import Element.Border as Border
import Element.Font as Font
import Html.Attributes as Attr
import IOStatus as IO
import Ontology.Configuration.Zone exposing (Zone(..))
import Ontology.MessageFlow exposing (MessageFlow(..))
import Prng.Uuid as Uuid
import Route exposing (Route, toString)
import Shared
import Time exposing (posixToMillis)
import View exposing (zero)
import View.Style as Style exposing (color, navbarHoverstyle)
import Websocket as WS


view : String -> Shared.Model -> Route -> Element Shared.Msg
view title s =
    if s.menu == Style.Desktop then
        desktop s

    else
        mobile title s


links : Shared.Model -> Route -> List (Element Shared.Msg)
links s r =
    if s.admin then
        adminLinks s r

    else
        userLinks s r


adminLinks : Shared.Model -> Route -> List (Element Shared.Msg)
adminLinks s r =
    menuitem s r Route.Home
        :: List.map
            (\e -> menuitem s r (Route.Entity e (Route.List { type_ = Nothing })))
            Route.allTypes
        ++ List.map
            (\e -> menuitem s r (Route.Entity e (Route.List { type_ = Nothing })))
            Route.allBehaviours


userLinks : Shared.Model -> Route -> List (Element Shared.Msg)
userLinks s r =
    menuitem s r Route.Home
        :: ((s.state.resourceTypes
                |> Dict.values
                |> List.filter (Route.isMenu s.state)
                |> List.map (\e -> menuitem s r (Route.Entity Route.Resource (Route.List { type_ = Just (Uuid.toString e.uuid) })))
            )
                ++ (s.state.eventTypes
                        |> Dict.values
                        |> List.filter (Route.isMenu s.state)
                        |> List.map (\e -> menuitem s r (Route.Entity Route.Event (Route.List { type_ = Just (Uuid.toString e.uuid) })))
                   )
                ++ (s.state.agentTypes
                        |> Dict.values
                        |> List.filter (Route.isMenu s.state)
                        |> List.map (\e -> menuitem s r (Route.Entity Route.Agent (Route.List { type_ = Just (Uuid.toString e.uuid) })))
                   )
                ++ (s.state.commitmentTypes
                        |> Dict.values
                        |> List.filter (Route.isMenu s.state)
                        |> List.map (\e -> menuitem s r (Route.Entity Route.Commitment (Route.List { type_ = Just (Uuid.toString e.uuid) })))
                   )
                ++ (s.state.contractTypes
                        |> Dict.values
                        |> List.filter (Route.isMenu s.state)
                        |> List.map (\e -> menuitem s r (Route.Entity Route.Contract (Route.List { type_ = Just (Uuid.toString e.uuid) })))
                   )
                ++ (s.state.processTypes
                        |> Dict.values
                        |> List.filter (Route.isMenu s.state)
                        |> List.map (\e -> menuitem s r (Route.Entity Route.Process (Route.List { type_ = Just (Uuid.toString e.uuid) })))
                   )
                ++ (s.state.groupTypes
                        |> Dict.values
                        |> List.filter (Route.isMenu s.state)
                        |> List.map (\e -> menuitem s r (Route.Entity Route.Group (Route.List { type_ = Just (Uuid.toString e.uuid) })))
                   )
                |> View.withDefaultContent
                    (row
                        [ Font.size 15, spacing 10, padding 10, width fill, mouseOver navbarHoverstyle, Background.color color.navbar.hover ]
                        [ el [ Background.color color.content.background, width (px 15), alignLeft ] (text " ")
                        , View.p "(no configuration yet)"
                        ]
                    )
           )


mobile : String -> Shared.Model -> Route -> Element Shared.Msg
mobile title s r =
    column [ width fill, padding 0, Font.color color.navbar.text, Background.color color.navbar.background ] <|
        List.intersperse
            (View.separator color.navbar.separator)
        <|
            View.hamburger title
                :: (if s.menu == Style.MobileClosed then
                        []

                    else
                        links s r
                   )


desktop : Shared.Model -> Route -> Element Shared.Msg
desktop s r =
    column
        [ width (px 250), padding 10, alignTop, height fill, Font.color color.navbar.text, Background.color color.navbar.background, clip ]
    <|
        List.intersperse (View.separator color.navbar.separator) (links s r)
            ++ [ column [ width fill, spacing 5, alignBottom ]
                    [ row [ centerX, Font.color color.navbar.text, padding 10, Font.size 15, Font.bold ] [ text "Studio ", newTabLink [ Font.regular ] { url = "/changelog", label = text <| "(version " ++ String.fromInt s.version ++ ")" } ]
                    , View.separator color.navbar.separator
                    , row [ width fill ]
                        [ column [ width fill, paddingXY 5 0 ]
                            [ el [ paddingXY 0 5, htmlAttribute <| Attr.title <| WS.toText s.wsstatus ] (text <| WS.toEmoji s.wsstatus ++ " WS")
                            , el [ htmlAttribute <| Attr.title <| IO.toText s.iostatus ] (text <| IO.toEmoji s.iostatus ++ " IO")
                            ]
                        , column [ Border.color color.navbar.separator, Border.widthEach { zero | left = 1 }, width fill, centerX, centerY ]
                            [ View.switch Shared.SwitchAdmin s.admin "user" "admin"
                            , View.switch Shared.SwitchOffline s.offline "online" "offline"
                            ]
                        ]
                    , column [ width fill ] (refusals s)
                    ]
               ]


{-| The reason of a refusal names items by their identifier: each one the
studio knows is said by its name, whatever punctuation follows it.
-}
named : Shared.Model -> String -> String
named s =
    let
        said word =
            Dict.get word s.state.types
                |> Maybe.map (\( uuid, t, _ ) -> displayZone s.state SmallcardZone t uuid)
                -- an item whose display gives nothing keeps its identifier: it is all that says which one it is
                |> Maybe.andThen
                    (\n ->
                        if String.isEmpty n then
                            Nothing

                        else
                            Just n
                    )

        -- an identifier is 36 characters: what follows it in the word is punctuation
        name word =
            said (String.left 36 word)
                |> Maybe.map (\n -> n ++ String.dropLeft 36 word)
                |> Maybe.withDefault word
    in
    String.words >> List.map name >> String.join " "


{-| The latest refusals, newest first. The browser keeps every refusal in its
journal: the older ones are counted, not listed, so that they do not fill the
screen for ever.
-}
refusals : Shared.Model -> List (Element msg)
refusals s =
    let
        warning string =
            paragraph [ paddingXY 5 5, Font.size 13, Font.color color.text.warning ] [ text string ]

        all =
            s.state.pendingMessages
                |> Dict.values
                |> List.filterMap
                    (\m ->
                        case m.meta.flow of
                            Error reason ->
                                Just ( m.meta.when, reason )

                            Requested ->
                                Nothing

                            Processed ->
                                Nothing
                    )
                |> List.sortBy (Tuple.first >> posixToMillis >> negate)

        earlier =
            List.length all - 2

        -- a refusal stays in the journal, and carries the day and hour its fact was entered: they tell an old one from a recent one.
        -- In UTC, and said so: the studio does not read the time zone of the browser yet
        moment when =
            Date.format "d MMM y" (Date.fromPosix Time.utc when)
                ++ " at "
                ++ String.padLeft 2 '0' (String.fromInt (Time.toHour Time.utc when))
                ++ ":"
                ++ String.padLeft 2 '0' (String.fromInt (Time.toMinute Time.utc when))
                ++ " UTC"
    in
    (List.take 2 all |> List.map (\( when, reason ) -> warning ("⚠ Refused, and not applied (entered on " ++ moment when ++ "): " ++ named s reason)))
        ++ (if earlier > 0 then
                [ warning ("and " ++ String.fromInt earlier ++ " earlier refused, not applied either") ]

            else
                []
           )


menuitem : Shared.Model -> Route -> Route -> Element msg
menuitem s currentRoute route =
    let
        active =
            case currentRoute of
                Route.Entity e1 v1 ->
                    case route of
                        Route.Entity e2 v2 ->
                            e1 == e2 && Route.toTypeFilter v1 == Route.toTypeFilter v2

                        _ ->
                            False

                _ ->
                    False
    in
    row
        ([ Font.size 15, spacing 10, padding 10, width fill, mouseOver navbarHoverstyle ]
            ++ (if active then
                    [ Background.color color.navbar.hover ]

                else
                    []
               )
        )
        [ el [ Background.color (Route.toColor route), width (px 15), alignLeft ] (text " ")
        , link
            (if active then
                [ Background.color color.navbar.hover ]

             else
                []
            )
            { url = toString route, label = text <| Route.toDesc s.state route }
        ]
