module Ontology.Status exposing
    ( Answer(..)
    , Born(..)
    , Mark
    , answerDecoder
    , answerEncoder
    , bornDecoder
    , bornEncoder
    , markDecoder
    , markEncoder
    )

import Json.Decode
import Json.Decode.Pipeline
import Json.Encode
import Prng.Uuid


type Born
    = Proposed
    | Auto


bornEncoder : Born -> Json.Encode.Value
bornEncoder a =
    case a of
        Proposed ->
            Json.Encode.string "Proposed"

        Auto ->
            Json.Encode.string "Auto"


bornDecoder : Json.Decode.Decoder Born
bornDecoder =
    Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "Proposed" ->
                        Json.Decode.succeed Proposed

                    "Auto" ->
                        Json.Decode.succeed Auto

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )


type Answer
    = Validated
    | Cancelled


answerEncoder : Answer -> Json.Encode.Value
answerEncoder a =
    case a of
        Validated ->
            Json.Encode.string "Validated"

        Cancelled ->
            Json.Encode.string "Cancelled"


answerDecoder : Json.Decode.Decoder Answer
answerDecoder =
    Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "Validated" ->
                        Json.Decode.succeed Validated

                    "Cancelled" ->
                        Json.Decode.succeed Cancelled

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )


type alias Mark =
    { item : Prng.Uuid.Uuid, status : Answer }


markEncoder : Mark -> Json.Encode.Value
markEncoder a =
    Json.Encode.object
        [ ( "item", Prng.Uuid.encode a.item )
        , ( "status", answerEncoder a.status )
        ]


markDecoder : Json.Decode.Decoder Mark
markDecoder =
    Json.Decode.succeed Mark
        |> Json.Decode.Pipeline.required "item" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "status" answerDecoder
