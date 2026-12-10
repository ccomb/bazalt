module Commitment.ViewPage exposing (Flags, Model, Msg, match, page)

import Configuration.Zone.View exposing (displayZone)
import DateTime
import Day exposing (DayInput)
import Dict
import Effect exposing (Effect)
import Element exposing (Element, column, row, spacing, text)
import Expression.Eval exposing (exeval)
import Expression.Rational as Rational
import Flow
import Group.View exposing (displayGroupTable)
import Ident.Identifiable exposing (getIdentifiers)
import Ident.View exposing (displayIdentifierDict)
import Ontology.Commitment.Commitment exposing (Commitment)
import Ontology.Configuration.Zone exposing (Zone(..))
import Ontology.Expression exposing (Expression)
import Ontology.Flow exposing (Flow)
import Ontology.Hierarchy.Type as HType
import Ontology.Payload as Payload
import Ontology.Type as Type exposing (Type)
import Ontology.Typed.Type as TType
import Prng.Uuid as Uuid exposing (Uuid)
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
    Type.TType TType.Commitment


mainHType : Type
mainHType =
    Type.HType HType.CommitmentType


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
    , qty : Maybe Expression
    , flow : Maybe Flow
    , type_ : Maybe Uuid
    , groups : List Uuid
    , when : Posix

    -- what the user changed in what ties the commitment to an exchange: the rest follows the journal
    , links : Links
    }


{-| What is being corrected in the links of a commitment. A link left alone
is not written again from a copy: it is the one the journal holds when the
page saves.
-}
type alias Links =
    { contract : Maybe (Maybe Uuid)
    , inReturnFor : Maybe (Maybe Uuid)
    , within : Maybe (Maybe Uuid)
    , agreed : Maybe DayInput
    }


untouched : Links
untouched =
    { contract = Nothing, inReturnFor = Nothing, within = Nothing, agreed = Nothing }


type Msg
    = Edit
    | Close
    | InputLinks Links
    | Save Commitment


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
        Route.Entity Route.Commitment (Route.View p) ->
            Uuid.fromString p.uuid |> Maybe.map (Flags route p.type_)

        _ ->
            Nothing


init : Shared.Model -> Flags -> ( Model, Effect Shared.Msg Msg )
init s f =
    let
        commitment =
            Dict.get (Uuid.toString f.uuid) s.state.commitments
    in
    ( { route = f.route
      , what = mainTType
      , uuid = f.uuid
      , type_ = Maybe.andThen third (Dict.get (Uuid.toString f.uuid) s.state.types)
      , provider = Maybe.map .provider commitment
      , receiver = Maybe.map .receiver commitment
      , qty = Maybe.map .qty commitment
      , flow = Maybe.map .flow commitment
      , groups =
            s.state.grouped
                |> Dict.filter (\_ link -> link.groupable == f.uuid)
                |> Dict.values
                |> List.map (\link -> link.group)
      , when = Maybe.map .when commitment |> Maybe.withDefault (millisToPosix 0)
      , links = untouched
      }
    , Effect.batch [ closeMenu f s.menu ]
    )


update : Shared.Model -> Msg -> Model -> ( Model, Effect Shared.Msg Msg )
update s msg model =
    case msg of
        Close ->
            ( model, Effect.fromCmd <| redirect s.navkey <| Route.Entity Route.Commitment <| Route.List { type_ = Maybe.map Uuid.toString model.type_ } )

        Edit ->
            ( model, Effect.fromCmd <| redirect s.navkey <| Route.Entity Route.Commitment <| Route.Edit { uuid = Uuid.toString model.uuid, type_ = Maybe.map Uuid.toString model.type_ } )

        InputLinks links ->
            ( { model | links = links }, Effect.none )

        Save commitment ->
            ( { model | links = untouched }, Shared.dispatch s (Payload.AddedCommitment commitment) )


view : Model -> View Msg
view model =
    { title = "Commitment"
    , attributes = []
    , element = viewContent model
    , route = model.route
    }


viewContent : Model -> Shared.Model -> Element Msg
viewContent model s =
    floatingContainer s
        (Just Close)
        "Commitment"
        [ button.primary (Ok Edit) "Edit" ]
        ([ Dict.get (Uuid.toString model.uuid) s.state.types
            |> Maybe.andThen (\( _, _, mpuuid ) -> Maybe.map (\puuid -> displayZone s.state SmallcardZone mainHType puuid) mpuuid)
            |> Maybe.withDefault ""
            |> h1
         , h2 ("Date: " ++ DateTime.toString s.zone model.when)
         , h2
            ("What: "
                ++ (model.qty |> Maybe.map (\expr -> exeval s.state { context = ( Type.TType TType.Commitment, model.uuid ) } s.state.values expr |> Result.map Rational.toFloatString |> Result.withDefault "invalid") |> Maybe.withDefault "(none)")
                ++ " "
                ++ (model.flow |> Maybe.map (\f -> displayZone s.state SmallcardZone (Flow.userTypeOf f) (Flow.uuidOf f)) |> Maybe.withDefault "(none)")
            )
         , h2 ("Provider: " ++ (model.provider |> Maybe.map (displayZone s.state SmallcardZone (Type.TType TType.Agent)) |> Maybe.withDefault "(none)"))
         , h2 ("Receiver: " ++ (model.receiver |> Maybe.map (displayZone s.state SmallcardZone (Type.TType TType.Agent)) |> Maybe.withDefault "(none)"))
         , text <| displayZone s.state SmallcardZone mainTType model.uuid
         , getIdentifiers s.state model.what model.uuid model.type_ False
            |> displayIdentifierDict ""
         , h2 "Values:"
         , getValues s.state.types s.state.valueTypes s.state.values model.what model.uuid model.type_ False
            |> displayValueDict s { context = ( Type.TType TType.Commitment, model.uuid ) } "(none)" s.state.values
         , h2 "Groups:"
         , model.groups
            |> List.map (\guuid -> displayZone s.state SmallcardZone (Type.TType TType.Group) guuid)
            |> displayGroupTable "(none)"
         , h2 "Fulfilled by:"
         , column [ spacing 10 ] <|
            case s.state.fulfilments |> Dict.values |> List.filter (\f -> f.commitment == model.uuid) of
                [] ->
                    [ text "(no event yet)" ]

                fulfilments ->
                    List.map (\f -> text <| Rational.display f.qty ++ " by " ++ displayZone s.state SmallcardZone (Type.TType TType.Event) f.event) fulfilments
         , text "An event is said to fulfil a commitment on the page of the event."
         ]
            ++ exchange model s
        )


{-| What makes two commitments one exchange: their contract, which one is
given in return for the other, and the day they were agreed on.
-}
exchange : Model -> Shared.Model -> List (Element Msg)
exchange model s =
    let
        select what muuid onInput title explain choices =
            flatSelect s.state
                { what = what
                , muuid = muuid
                , onInput = onInput
                , title = title
                , explain = explain
                , empty = "(There is none yet to choose from)"
                , additional = Nothing
                }
                choices

        others =
            s.state.commitments |> Dict.remove (Uuid.toString model.uuid)

        uuids =
            Dict.map (\_ c -> c.uuid)

        named title found =
            case Dict.values found of
                [] ->
                    []

                some ->
                    [ row [ spacing 10 ] (h2 title :: List.map (\c -> text (displayZone s.state SmallcardZone mainTType c.uuid)) some) ]
    in
    case Dict.get (Uuid.toString model.uuid) s.state.commitments of
        Nothing ->
            []

        Just known ->
            let
                links =
                    model.links

                contract =
                    links.contract |> Maybe.withDefault known.contract

                inReturnFor =
                    links.inReturnFor |> Maybe.withDefault known.inReturnFor

                within =
                    links.within |> Maybe.withDefault known.within

                agreed =
                    links.agreed |> Maybe.withDefault (Day.toIso known.agreed)

                -- the pair is said on one of its two commitments: the other one reads it here
                given =
                    others |> Dict.filter (\_ c -> c.inReturnFor == Just model.uuid)

                -- a call repeats the parties and the resource of what it is made within
                broader =
                    others |> Dict.filter (\_ c -> c.provider == known.provider && c.receiver == known.receiver && Flow.uuidOf c.flow == Flow.uuidOf known.flow)
            in
            [ h2 "Exchange:"
            , p "A price is two commitments: what is given, and what is owed in return for it. Say it on one of the two only. The terms of the contract type (a tax, a due date) then apply, counted from the day agreed on."
            , select (Type.TType TType.Contract) contract (\u -> InputLinks { links | contract = Just u }) "Contract:" "Choose the contract this commitment is a clause of" (s.state.contracts |> Dict.map (\_ c -> c.uuid))
            ]
                ++ (if Dict.isEmpty given then
                        [ select mainTType inReturnFor (\u -> InputLinks { links | inReturnFor = Just u }) "In return for:" "Choose the commitment this one is given in return for (the money owed, in return for the goods)" (uuids others) ]

                    else
                        named "Given in return for it:" given
                   )
                ++ [ select mainTType within (\u -> InputLinks { links | within = Just u }) "Within:" "Optional: the broader commitment this one is made within (a call within a volume agreed for the year), between the same agents and for the same resource" (uuids broader) ]
                ++ named "Made within it:" (others |> Dict.filter (\_ c -> c.within == Just model.uuid))
                ++ [ row [ spacing 10 ]
                        [ text "Agreed on"
                        , Day.input "agreed" (\day -> InputLinks { links | agreed = Just day }) agreed
                        , button.primary
                            (Day.fromIso agreed
                                |> Result.map (\day -> Save { known | contract = contract, inReturnFor = inReturnFor, within = within, agreed = day })
                            )
                            "Save the exchange"
                        ]
                   ]
