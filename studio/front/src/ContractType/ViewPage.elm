module ContractType.ViewPage exposing (Flags, Model, Msg, match, page)

import Configuration.Zone.View exposing (displayZone)
import ContractType.TermForm as TermForm
import Dict
import Effect exposing (Effect)
import Element exposing (Element, column, fill, paragraph, row, spacing, text, width)
import Group.View exposing (displayGroupTable)
import Ident.Identifiable exposing (getIdentifiers)
import Ident.View exposing (displayIdentifierDict)
import Ontology.Configuration.Zone exposing (Zone(..))
import Ontology.ContractType.ContractType exposing (ContractType)
import Ontology.ContractType.Term exposing (Reach(..), Term)
import Ontology.Hierarchy.Type as HType
import Ontology.Payload as Payload
import Ontology.Type as Type exposing (Type)
import Ontology.Typed.Type as TType
import Prng.Uuid as Uuid exposing (Uuid)
import Random.Pcg.Extended as Random
import Route exposing (Route, redirect)
import Shared
import Spa.Page
import Util exposing (third)
import Value.Valuable exposing (getValues)
import Value.View exposing (displayValueDict)
import View exposing (View, button, closeMenu, floatingContainer, h2, p)


mainHType : Type
mainHType =
    Type.HType HType.ContractType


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

    -- the term being entered or corrected, when its form is open
    , term : Maybe TermForm.Model
    }


type Msg
    = Edit
    | Close
    | OpenTerm TermForm.Model
    | CloseTerm
    | TermMsg TermForm.Msg
    | Save ContractType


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
        Route.Entity Route.ContractType (Route.View p) ->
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
      , term = Nothing
      }
    , closeMenu f s.menu
    )


update : Shared.Model -> Msg -> Model -> ( Model, Effect Shared.Msg Msg )
update s msg model =
    case msg of
        Close ->
            ( model, Effect.fromCmd <| redirect s.navkey <| Route.Entity Route.ContractType <| Route.List { type_ = Maybe.map Uuid.toString model.type_ } )

        Edit ->
            ( model, Effect.fromCmd <| redirect s.navkey <| Route.Entity Route.ContractType <| Route.Edit { uuid = Uuid.toString model.uuid, type_ = Nothing } )

        OpenTerm form ->
            ( { model | term = Just form }, Effect.none )

        CloseTerm ->
            ( { model | term = Nothing }, Effect.none )

        TermMsg termMsg ->
            ( { model | term = Maybe.map (TermForm.update termMsg) model.term }, Effect.none )

        Save contractType ->
            ( { model | term = Nothing }, Shared.dispatch s (Payload.AddedContractType contractType) )


{-| The terms with one more, or with the one of the same identifier said again in its place.
-}
withTerm : Term -> List Term -> List Term
withTerm term terms =
    if List.any (\t -> t.uuid == term.uuid) terms then
        List.map
            (\t ->
                if t.uuid == term.uuid then
                    term

                else
                    t
            )
            terms

    else
        terms ++ [ term ]


view : Model -> View Msg
view model =
    { title = "Contract Type"
    , attributes = []
    , element = viewContent model
    , route = model.route
    }


viewContent : Model -> Shared.Model -> Element Msg
viewContent model s =
    let
        fresh =
            Tuple.first (Random.step Uuid.generator s.currentSeed)

        terms =
            case Dict.get (Uuid.toString model.uuid) s.state.contractTypes of
                Nothing ->
                    []

                Just known ->
                    [ h2 "Terms:"
                    , p "What every exchange under a contract of this type carries without saying it again: a tax, a due date. The commitments a term creates are computed, never written: the views of the gateway show them."
                    , row [ spacing 10 ]
                        (case known.reach of
                            OwnContracts ->
                                [ text "They apply to the contracts of this type."
                                , button.secondary (Ok (Save { known | reach = EveryExchange })) "Apply to every exchange (a tax law)"
                                ]

                            EveryExchange ->
                                [ text "They apply to every exchange, whatever its contract (a tax law)."
                                , button.secondary (Ok (Save { known | reach = OwnContracts })) "Apply to its own contracts only"
                                ]
                        )
                    , column [ spacing 10, width fill ] <|
                        if List.isEmpty known.terms then
                            [ text "(none)" ]

                        else
                            List.map
                                (\term ->
                                    row [ spacing 10, width fill ]
                                        [ paragraph [ width fill ] [ text (TermForm.sentence s.state term) ]
                                        , button.secondary (TermForm.edit term |> Maybe.map OpenTerm |> Result.fromMaybe "This term says more than the form can hold: correct it through the gateway") "Correct"
                                        , button.secondary (Ok (Save { known | terms = List.filter (\t -> t.uuid /= term.uuid) known.terms })) "Remove"
                                        ]
                                )
                                known.terms
                    , case model.term of
                        Nothing ->
                            button.primary (Ok (OpenTerm TermForm.init)) "Add a term"

                        Just form ->
                            column [ spacing 15, width fill ]
                                [ Element.map TermMsg (TermForm.view s.state form)
                                , row [ spacing 10 ]
                                    [ button.primary (TermForm.toTerm fresh form |> Result.map (\term -> Save { known | terms = withTerm term known.terms })) "Save the term"
                                    , button.secondary (Ok CloseTerm) "Cancel"
                                    ]
                                , case TermForm.toTerm fresh form of
                                    Ok term ->
                                        paragraph [] [ text (TermForm.sentence s.state term) ]

                                    Err missing ->
                                        text missing
                                ]
                    ]
    in
    floatingContainer s
        (Just Close)
        "Contract Type"
        [ button.primary (Ok Edit) "Edit" ]
        ([ h2 "Identifiers:"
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
            |> displayValueDict s { context = ( Type.HType HType.ContractType, model.uuid ) } "(none)" s.state.values
         , h2 "Groups:"
         , model.groups
            |> List.map (\guuid -> displayZone s.state SmallcardZone (Type.TType TType.Group) guuid)
            |> displayGroupTable "(none)"
         ]
            ++ terms
        )
