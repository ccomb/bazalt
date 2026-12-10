module Ontology.ContractType.Term exposing
    ( Amount
    , Base(..)
    , Creation
    , DueStep(..)
    , Effect(..)
    , Party(..)
    , Reach(..)
    , Share
    , Term
    , Trigger(..)
    , amountDecoder
    , amountEncoder
    , baseDecoder
    , baseEncoder
    , creationDecoder
    , creationEncoder
    , dueStepDecoder
    , dueStepEncoder
    , effectDecoder
    , effectEncoder
    , partyDecoder
    , partyEncoder
    , reachDecoder
    , reachEncoder
    , shareDecoder
    , shareEncoder
    , termDecoder
    , termEncoder
    , triggerDecoder
    , triggerEncoder
    )

import Json.Decode
import Json.Decode.Pipeline
import Json.Encode
import Maybe.Extra
import Ontology.Prim
import Ontology.Scope
import Prng.Uuid
import Time


type alias Term =
    { uuid : Prng.Uuid.Uuid
    , trigger : Trigger
    , since : Time.Posix
    , ended : Maybe Time.Posix
    , effect : Effect
    }


termEncoder : Term -> Json.Encode.Value
termEncoder a =
    Json.Encode.object
        [ ( "uuid", Prng.Uuid.encode a.uuid )
        , ( "trigger", triggerEncoder a.trigger )
        , ( "since", Ontology.Prim.posixEncoder a.since )
        , ( "ended", Maybe.Extra.unwrap Json.Encode.null Ontology.Prim.posixEncoder a.ended )
        , ( "effect", effectEncoder a.effect )
        ]


termDecoder : Json.Decode.Decoder Term
termDecoder =
    Json.Decode.succeed Term
        |> Json.Decode.Pipeline.required "uuid" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "trigger" triggerDecoder
        |> Json.Decode.Pipeline.required "since" Ontology.Prim.posixDecoder
        |> Json.Decode.Pipeline.required "ended" (Json.Decode.nullable Ontology.Prim.posixDecoder)
        |> Json.Decode.Pipeline.required "effect" effectDecoder


type Trigger
    = WhenCommitted Ontology.Scope.Scope
    | WhenFulfilled Ontology.Scope.Scope


triggerEncoder : Trigger -> Json.Encode.Value
triggerEncoder a =
    case a of
        WhenCommitted b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "WhenCommitted" )
                , ( "value", Ontology.Scope.scopeEncoder b )
                ]

        WhenFulfilled b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "WhenFulfilled" )
                , ( "value", Ontology.Scope.scopeEncoder b )
                ]


triggerDecoder : Json.Decode.Decoder Trigger
triggerDecoder =
    Json.Decode.field "type" Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "WhenCommitted" ->
                        Json.Decode.succeed WhenCommitted
                            |> Json.Decode.Pipeline.required "value" Ontology.Scope.scopeDecoder

                    "WhenFulfilled" ->
                        Json.Decode.succeed WhenFulfilled
                            |> Json.Decode.Pipeline.required "value" Ontology.Scope.scopeDecoder

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )


type Effect
    = AddsToPrice Share
    | Schedules Amount
    | Creates Creation


effectEncoder : Effect -> Json.Encode.Value
effectEncoder a =
    case a of
        AddsToPrice b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "AddsToPrice" )
                , ( "value", shareEncoder b )
                ]

        Schedules b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "Schedules" )
                , ( "value", amountEncoder b )
                ]

        Creates b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "Creates" )
                , ( "value", creationEncoder b )
                ]


effectDecoder : Json.Decode.Decoder Effect
effectDecoder =
    Json.Decode.field "type" Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "AddsToPrice" ->
                        Json.Decode.succeed AddsToPrice
                            |> Json.Decode.Pipeline.required "value" shareDecoder

                    "Schedules" ->
                        Json.Decode.succeed Schedules
                            |> Json.Decode.Pipeline.required "value" amountDecoder

                    "Creates" ->
                        Json.Decode.succeed Creates
                            |> Json.Decode.Pipeline.required "value" creationDecoder

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )


type alias Amount =
    { share : Share, base : Base, due : List DueStep }


amountEncoder : Amount -> Json.Encode.Value
amountEncoder a =
    Json.Encode.object
        [ ( "share", shareEncoder a.share )
        , ( "base", baseEncoder a.base )
        , ( "due", Json.Encode.list dueStepEncoder a.due )
        ]


amountDecoder : Json.Decode.Decoder Amount
amountDecoder =
    Json.Decode.succeed Amount
        |> Json.Decode.Pipeline.required "share" shareDecoder
        |> Json.Decode.Pipeline.required "base" baseDecoder
        |> Json.Decode.Pipeline.required "due" (Json.Decode.list dueStepDecoder)


type alias Share =
    { ratio : Ontology.Prim.Rational, roundTo : Ontology.Prim.Rational }


shareEncoder : Share -> Json.Encode.Value
shareEncoder a =
    Json.Encode.object
        [ ( "ratio", Ontology.Prim.rationalEncoder a.ratio )
        , ( "roundTo", Ontology.Prim.rationalEncoder a.roundTo )
        ]


shareDecoder : Json.Decode.Decoder Share
shareDecoder =
    Json.Decode.succeed Share
        |> Json.Decode.Pipeline.required "ratio" Ontology.Prim.rationalDecoder
        |> Json.Decode.Pipeline.required "roundTo" Ontology.Prim.rationalDecoder


type Base
    = BeforeAdditions
    | WithAdditions


baseEncoder : Base -> Json.Encode.Value
baseEncoder a =
    case a of
        BeforeAdditions ->
            Json.Encode.string "BeforeAdditions"

        WithAdditions ->
            Json.Encode.string "WithAdditions"


baseDecoder : Json.Decode.Decoder Base
baseDecoder =
    Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "BeforeAdditions" ->
                        Json.Decode.succeed BeforeAdditions

                    "WithAdditions" ->
                        Json.Decode.succeed WithAdditions

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )


type alias Creation =
    { type_ : Prng.Uuid.Uuid
    , provider : Party
    , receiver : Party
    , amount : Amount
    , expressedIn : Maybe Prng.Uuid.Uuid
    , among : Ontology.Scope.Scope
    }


creationEncoder : Creation -> Json.Encode.Value
creationEncoder a =
    Json.Encode.object
        [ ( "type_", Prng.Uuid.encode a.type_ )
        , ( "provider", partyEncoder a.provider )
        , ( "receiver", partyEncoder a.receiver )
        , ( "amount", amountEncoder a.amount )
        , ( "expressedIn", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.expressedIn )
        , ( "among", Ontology.Scope.scopeEncoder a.among )
        ]


creationDecoder : Json.Decode.Decoder Creation
creationDecoder =
    Json.Decode.succeed Creation
        |> Json.Decode.Pipeline.required "type_" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "provider" partyDecoder
        |> Json.Decode.Pipeline.required "receiver" partyDecoder
        |> Json.Decode.Pipeline.required "amount" amountDecoder
        |> Json.Decode.Pipeline.required "expressedIn" (Json.Decode.nullable Prng.Uuid.decoder)
        |> Json.Decode.Pipeline.required "among" Ontology.Scope.scopeDecoder


type Party
    = TriggerProvider
    | TriggerReceiver
    | Named Prng.Uuid.Uuid


partyEncoder : Party -> Json.Encode.Value
partyEncoder a =
    case a of
        TriggerProvider ->
            Json.Encode.object [ ( "type", Json.Encode.string "TriggerProvider" ) ]

        TriggerReceiver ->
            Json.Encode.object [ ( "type", Json.Encode.string "TriggerReceiver" ) ]

        Named b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "Named" )
                , ( "value", Prng.Uuid.encode b )
                ]


partyDecoder : Json.Decode.Decoder Party
partyDecoder =
    Json.Decode.field "type" Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "TriggerProvider" ->
                        Json.Decode.succeed TriggerProvider

                    "TriggerReceiver" ->
                        Json.Decode.succeed TriggerReceiver

                    "Named" ->
                        Json.Decode.succeed Named
                            |> Json.Decode.Pipeline.required "value" Prng.Uuid.decoder

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )


type DueStep
    = AddDays Int
    | EndOfMonth
    | NextDayOfMonth Int


dueStepEncoder : DueStep -> Json.Encode.Value
dueStepEncoder a =
    case a of
        AddDays b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "AddDays" )
                , ( "value", Json.Encode.int b )
                ]

        EndOfMonth ->
            Json.Encode.object [ ( "type", Json.Encode.string "EndOfMonth" ) ]

        NextDayOfMonth b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "NextDayOfMonth" )
                , ( "value", Json.Encode.int b )
                ]


dueStepDecoder : Json.Decode.Decoder DueStep
dueStepDecoder =
    Json.Decode.field "type" Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "AddDays" ->
                        Json.Decode.succeed AddDays
                            |> Json.Decode.Pipeline.required "value" Json.Decode.int

                    "EndOfMonth" ->
                        Json.Decode.succeed EndOfMonth

                    "NextDayOfMonth" ->
                        Json.Decode.succeed NextDayOfMonth
                            |> Json.Decode.Pipeline.required "value" Json.Decode.int

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )


type Reach
    = OwnContracts
    | EveryExchange


reachEncoder : Reach -> Json.Encode.Value
reachEncoder a =
    case a of
        OwnContracts ->
            Json.Encode.string "OwnContracts"

        EveryExchange ->
            Json.Encode.string "EveryExchange"


reachDecoder : Json.Decode.Decoder Reach
reachDecoder =
    Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "OwnContracts" ->
                        Json.Decode.succeed OwnContracts

                    "EveryExchange" ->
                        Json.Decode.succeed EveryExchange

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )
