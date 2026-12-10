module ResourceType.ViewPage exposing (Flags, Model, Msg, match, page)

import Configuration.Zone.View exposing (displayZone)
import Day exposing (DayInput)
import Dict
import Effect exposing (Effect)
import Element exposing (Element, column, row, spacing, text)
import Expression.Rational as Rational
import Expression.RationalInput as RationalInput exposing (RationalInput)
import Group.View exposing (displayGroupTable)
import Ident.Identifiable exposing (getIdentifiers)
import Ident.View exposing (displayIdentifierDict)
import Ontology.Configuration.Zone exposing (Zone(..))
import Ontology.Hierarchy.Type as HType
import Ontology.Payload as Payload
import Ontology.ResourceType.Equivalence exposing (Equivalence)
import Ontology.Type as Type exposing (Type)
import Ontology.Typed.Type as TType
import Prng.Uuid as Uuid exposing (Uuid)
import ResourceType.Equivalence as Equivalence
import Route exposing (Route, redirect)
import Shared
import Spa.Page
import Util exposing (third)
import Value.Valuable exposing (getValues)
import Value.View exposing (displayValueDict)
import View exposing (View, button, closeMenu, floatingContainer, h2, p)
import View.FlatSelect exposing (flatSelect)


mainHType : Type
mainHType =
    Type.HType HType.ResourceType


type alias Flags =
    { route : Route
    , uuid : Uuid
    }


type alias Model =
    { route : Route
    , what : Type
    , uuid : Uuid
    , type_ : Maybe Uuid
    , groups : List Uuid

    -- the equivalence being entered: one of this type is worth that many of another
    , worthOf : Maybe Uuid
    , worth : RationalInput
    , since : DayInput
    }


type Msg
    = Edit
    | Close
    | InputWorthOf (Maybe Uuid)
    | InputWorth RationalInput
    | InputSince DayInput
    | Define Equivalence


page : Shared.Model -> Spa.Page.Page Flags Shared.Msg (View Msg) Model Msg
page s =
    Spa.Page.element
        { init = init s
        , update = update s
        , view = view
        , subscriptions = \_ -> Sub.none
        }


match : Route -> Maybe Flags
match route =
    case route of
        Route.Entity Route.ResourceType (Route.View p) ->
            Uuid.fromString p.uuid |> Maybe.map (Flags route)

        _ ->
            Nothing


init : Shared.Model -> Flags -> ( Model, Effect Shared.Msg Msg )
init s f =
    ( { route = f.route
      , what = mainHType
      , uuid = f.uuid
      , type_ = Maybe.andThen third (Dict.get (Uuid.toString f.uuid) s.state.types)
      , groups =
            s.state.grouped
                |> Dict.filter (\_ link -> link.groupable == f.uuid)
                |> Dict.values
                |> List.map (\link -> link.group)
      , worthOf = Nothing
      , worth = ""
      , since = ""
      }
    , closeMenu f s.menu
    )


update : Shared.Model -> Msg -> Model -> ( Model, Effect Shared.Msg Msg )
update s msg model =
    case msg of
        Close ->
            ( model, Effect.fromCmd <| redirect s.navkey <| Route.Entity Route.ResourceType <| Route.List { type_ = Maybe.map Uuid.toString model.type_ } )

        Edit ->
            ( model, Effect.fromCmd <| redirect s.navkey <| Route.Entity Route.ResourceType <| Route.Edit { uuid = Uuid.toString model.uuid, type_ = Nothing } )

        InputWorthOf muuid ->
            ( { model | worthOf = muuid }, Effect.none )

        InputWorth worth ->
            ( { model | worth = worth }, Effect.none )

        InputSince since ->
            ( { model | since = since }, Effect.none )

        Define equivalence ->
            ( { model | worthOf = Nothing, worth = "", since = "" }, Shared.dispatch s (Payload.DefinedEquivalence equivalence) )


{-| The equivalence the form says, or what is still missing.
-}
entered : Model -> Result String Equivalence
entered model =
    Result.map3 (Equivalence model.uuid)
        (Result.fromMaybe "Choose the other resource type" model.worthOf)
        (Rational.fromString model.worth
            |> Result.andThen
                (\r ->
                    if r.numerator * r.denominator > 0 then
                        Ok r

                    else
                        Err "The number is above zero"
                )
        )
        (Day.fromIso model.since)


view : Model -> View Msg
view model =
    { title = "Resource Type"
    , attributes = []
    , element = viewContent model
    , route = model.route
    }


viewContent : Model -> Shared.Model -> Element Msg
viewContent model s =
    let
        name =
            displayZone s.state SmallcardZone mainHType
    in
    floatingContainer s
        (Just Close)
        "Resource Type"
        [ button.primary (Ok Edit) "Edit" ]
        [ h2 "Identifiers:"
        , text <| displayZone s.state SmallcardZone mainHType model.uuid
        , getIdentifiers s.state model.what model.uuid model.type_ False
            |> displayIdentifierDict "(none)"
        , h2 "Type:"
        , Dict.get (Uuid.toString model.uuid) s.state.types
            |> Maybe.andThen (\( _, _, mpuuid ) -> Maybe.map (\puuid -> displayZone s.state SmallcardZone mainHType puuid) mpuuid)
            |> Maybe.withDefault ""
            |> text
        , h2 "Values:"
        , getValues s.state.types s.state.valueTypes s.state.values model.what model.uuid model.type_ False
            |> displayValueDict s { context = ( Type.HType HType.ResourceType, model.uuid ) } "(none)" s.state.values
        , h2 "Groups:"
        , model.groups
            |> List.map (\guuid -> displayZone s.state SmallcardZone (Type.TType TType.Group) guuid)
            |> displayGroupTable "(none)"
        , h2 "Equivalences:"
        , p "What one of this resource type is worth in another one: a price, an exchange rate, a pallet in kilos. It is read both ways, so those said from the other resource type are listed too. It also holds for the types under this one, and between two resource types the latest one that holds on a day is the one read."
        , column [ spacing 5 ] <|
            case Equivalence.of_ model.uuid s.state.equivalences of
                [] ->
                    [ text "(none)" ]

                equivalences ->
                    List.map
                        (\e -> text <| "1 " ++ name model.uuid ++ " = " ++ Rational.display e.factor ++ " " ++ name e.to ++ ", from " ++ Day.toIso e.since)
                        equivalences
        , flatSelect s.state
            { what = mainHType
            , muuid = model.worthOf
            , onInput = InputWorthOf
            , title = "Counted in:"
            , explain = "Choose the resource type this one is counted in"
            , empty = "(There is no other Resource Type yet)"
            , additional = Nothing
            }
            (s.state.resourceTypes |> Dict.remove (Uuid.toString model.uuid) |> Dict.map (\_ a -> a.uuid))
        , row [ spacing 10 ]
            [ text <| "1 " ++ name model.uuid ++ " ="
            , RationalInput.inputText
                (\input ->
                    if input == "" then
                        Err ""

                    else
                        Rational.fromString input
                )
                "worth"
                (Just "1.08 or 27/25")
                InputWorth
                model.worth
            , text <| (model.worthOf |> Maybe.map name |> Maybe.withDefault "") ++ " from"
            , Day.input "since" InputSince model.since
            , button.primary (Result.map Define (entered model)) "Define"
            ]
        ]
