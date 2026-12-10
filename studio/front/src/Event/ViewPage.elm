module Event.ViewPage exposing (Flags, Model, Msg, match, page)

import Configuration.Zone.View exposing (displayZone)
import DateTime
import Dict exposing (Dict)
import Effect exposing (Effect)
import Element exposing (Element, column, row, spacing, text)
import Expression.Rational as Rational
import Expression.RationalInput as RationalInput exposing (RationalInput)
import Flow
import Group.View exposing (displayGroupTable)
import Ident.Identifiable exposing (getIdentifiers)
import Ident.View exposing (displayIdentifierDict)
import Ontology.Commitment.Fulfilment exposing (Fulfilment)
import Ontology.Configuration.Zone exposing (Zone(..))
import Ontology.Flow exposing (Flow)
import Ontology.Hierarchy.Type as HType
import Ontology.Payload as Payload
import Ontology.Prim exposing (Rational)
import Ontology.Process.Reconcile exposing (Reconciliation)
import Ontology.Type as Type exposing (Type)
import Ontology.Typed.Type as TType
import Prng.Uuid as Uuid exposing (Uuid)
import Process.Reconcile.View
import Route exposing (Route, redirect)
import Shared
import Spa.Page
import Time exposing (Posix, millisToPosix)
import Util exposing (third)
import Value.Valuable exposing (getValues)
import Value.View exposing (displayValueDict)
import View exposing (View, button, closeMenu, floatingContainer, h1, h2, p)
import View.FlatSelect exposing (flatSelect)


mainTType : Type
mainTType =
    Type.TType TType.Event


mainHType : Type
mainHType =
    Type.HType HType.EventType


type alias Flags =
    { route : Route
    , tuuid : Maybe String
    , uuid : Uuid
    }


type alias Model =
    { route : Route
    , what : Type
    , uuid : Uuid
    , provider : Maybe Uuid
    , receiver : Maybe Uuid
    , flow : Maybe Flow
    , type_ : Maybe Uuid
    , groups : List Uuid
    , when : Posix
    , reconciliations : Dict String Reconciliation

    -- the fulfilment being entered: this event fulfils that much of a commitment
    , fulfils : Maybe Uuid
    , fulfilQty : RationalInput
    }


type Msg
    = Edit
    | Close
    | ViewProcess Uuid
    | Unreconciled Reconciliation
    | InputFulfils (Maybe Uuid)
    | InputFulfilQty RationalInput
    | Fulfil Fulfilment
    | Unfulfil Fulfilment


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
        Route.Entity Route.Event (Route.View p) ->
            Uuid.fromString p.uuid |> Maybe.map (Flags route p.type_)

        _ ->
            Nothing


init : Shared.Model -> Flags -> ( Model, Effect Shared.Msg Msg )
init s f =
    let
        event =
            Dict.get (Uuid.toString f.uuid) s.state.events
    in
    ( { route = f.route
      , what = mainTType
      , uuid = f.uuid
      , type_ = Maybe.andThen third (Dict.get (Uuid.toString f.uuid) s.state.types)
      , provider = Maybe.map .provider event
      , receiver = Maybe.map .receiver event
      , flow = Maybe.map .flow event
      , groups =
            s.state.grouped
                |> Dict.filter (\_ link -> link.groupable == f.uuid)
                |> Dict.values
                |> List.map (\link -> link.group)
      , when = Maybe.map .when event |> Maybe.withDefault (millisToPosix 0)
      , reconciliations =
            s.state.reconciliations
                |> Dict.filter (\_ r -> r.event == f.uuid)
      , fulfils = Nothing
      , fulfilQty = ""
      }
    , Effect.batch [ closeMenu f s.menu ]
    )


update : Shared.Model -> Msg -> Model -> ( Model, Effect Shared.Msg Msg )
update s msg model =
    case msg of
        Close ->
            ( model, Effect.fromCmd <| redirect s.navkey <| Route.Entity Route.Event <| Route.List { type_ = Maybe.map Uuid.toString model.type_ } )

        Edit ->
            ( model, Effect.fromCmd <| redirect s.navkey <| Route.Entity Route.Event <| Route.Edit { uuid = Uuid.toString model.uuid, type_ = Maybe.map Uuid.toString model.type_ } )

        ViewProcess uuid ->
            ( model, Route.redirect s.navkey (Route.Entity Route.Process (Route.View { uuid = Uuid.toString uuid, type_ = Nothing })) |> Effect.fromCmd )

        Unreconciled r ->
            ( model
            , Shared.dispatch s (Payload.Unreconciled r)
            )

        InputFulfils muuid ->
            ( { model | fulfils = muuid }, Effect.none )

        InputFulfilQty qty ->
            ( { model | fulfilQty = qty }, Effect.none )

        Fulfil fulfilment ->
            ( { model | fulfils = Nothing, fulfilQty = "" }, Shared.dispatch s (Payload.Fulfilled fulfilment) )

        Unfulfil fulfilment ->
            ( model, Shared.dispatch s (Payload.Unfulfilled fulfilment) )


{-| The quantity an event fulfils: above zero, as the gateway asks. A part of
zero would keep the commitment from being removed while fulfilling nothing,
and a negative one would hide what another event fulfils beyond the promise.
-}
above0 : RationalInput -> Result String Rational
above0 input =
    Rational.fromString input
        |> Result.mapError (always "Give the quantity fulfilled")
        |> Result.andThen
            (\r ->
                if r.numerator * r.denominator > 0 then
                    Ok r

                else
                    Err "The quantity fulfilled is above zero"
            )


view : Model -> View Msg
view model =
    { title = "Event"
    , attributes = []
    , element = viewContent model
    , route = model.route
    }


viewContent : Model -> Shared.Model -> Element Msg
viewContent model s =
    let
        allocated =
            model.reconciliations |> Dict.foldl (\_ v q -> Rational.add v.qty q) Rational.zero

        unallocated =
            Rational.add Rational.one (Rational.neg allocated)
    in
    floatingContainer s
        (Just Close)
        "Event"
        [ button.primary (Ok Edit) "Edit" ]
        [ Dict.get (Uuid.toString model.uuid) s.state.types
            |> Maybe.andThen (\( _, _, mpuuid ) -> Maybe.map (\puuid -> displayZone s.state SmallcardZone mainHType puuid) mpuuid)
            |> Maybe.withDefault ""
            |> h1
        , h2 ("Date: " ++ DateTime.toString s.zone model.when)
        , h2
            ("What: "
                ++ (model.flow |> Maybe.map (\f -> displayZone s.state SmallcardZone (Flow.userTypeOf f) (Flow.uuidOf f)) |> Maybe.withDefault "(none)")
            )
        , h2 <| "Unallocated: " ++ Rational.toFloatString unallocated
        , h2 ("Provider: " ++ (model.provider |> Maybe.map (displayZone s.state SmallcardZone (Type.TType TType.Agent)) |> Maybe.withDefault "(none)"))
        , h2 ("Receiver: " ++ (model.receiver |> Maybe.map (displayZone s.state SmallcardZone (Type.TType TType.Agent)) |> Maybe.withDefault "(none)"))
        , text <| displayZone s.state SmallcardZone mainTType model.uuid
        , getIdentifiers s.state model.what model.uuid model.type_ False
            |> displayIdentifierDict ""
        , h2 "Values:"
        , getValues s.state.types s.state.valueTypes s.state.values model.what model.uuid model.type_ False
            |> displayValueDict s { context = ( Type.TType TType.Event, model.uuid ) } "(none)" s.state.values
        , h2 "Groups:"
        , model.groups
            |> List.map (\guuid -> displayZone s.state SmallcardZone (Type.TType TType.Group) guuid)
            |> displayGroupTable "(none)"
        , h2 "Is part of the following processes :"
        , row [ spacing 5 ]
            (model.reconciliations
                |> Dict.values
                |> List.map
                    (\r ->
                        Process.Reconcile.View.viewAsProcess s.state ViewProcess Unreconciled r
                    )
            )
        , h2 "Fulfils:"
        , p "The commitments this event carries out, and how much of each: a delivery fulfils an order, a payment fulfils the money owed. Said again for the same commitment, the quantity is corrected."
        , column [ spacing 10 ] <|
            case s.state.fulfilments |> Dict.values |> List.filter (\f -> f.event == model.uuid) of
                [] ->
                    [ text "(nothing)" ]

                fulfilments ->
                    List.map
                        (\f ->
                            row [ spacing 10 ]
                                [ text <| Rational.display f.qty ++ " of " ++ displayZone s.state SmallcardZone (Type.TType TType.Commitment) f.commitment
                                , button.secondary (Ok (Unfulfil f)) "Take back"
                                ]
                        )
                        fulfilments
        , flatSelect s.state
            { what = Type.TType TType.Commitment
            , muuid = model.fulfils
            , onInput = InputFulfils
            , title = "Commitment:"
            , explain = "Choose the commitment this event fulfils"
            , empty = "(There is no Commitment yet)"
            , additional = Nothing
            }
            (s.state.commitments |> Dict.map (\_ c -> c.uuid))
        , row [ spacing 10 ]
            [ text "Quantity fulfilled:"
            , RationalInput.inputText
                (\input ->
                    if input == "" then
                        Err ""

                    else
                        above0 input
                )
                "fulfilQty"
                (Just "10 or 2.5")
                InputFulfilQty
                model.fulfilQty
            , button.primary
                (Result.map2 (\commitment qty -> Fulfil { event = model.uuid, commitment = commitment, qty = qty })
                    (Result.fromMaybe "Choose the commitment" model.fulfils)
                    (above0 model.fulfilQty)
                )
                "Fulfil"
            ]
        ]
