module Ontology.Configuration.Table.FollowUpColumn exposing
    ( FollowUpColumn(..)
    , followUpColumnDecoder
    , followUpColumnEncoder
    )

import Json.Decode
import Json.Encode


type FollowUpColumn
    = Due
    | Contract
    | Provider
    | Receiver
    | Partner
    | Resource
    | ResourceType
    | Promised
    | Called
    | Fulfilled
    | LeftToCall
    | LeftToFulfil


followUpColumnEncoder : FollowUpColumn -> Json.Encode.Value
followUpColumnEncoder a =
    case a of
        Due ->
            Json.Encode.string "Due"

        Contract ->
            Json.Encode.string "Contract"

        Provider ->
            Json.Encode.string "Provider"

        Receiver ->
            Json.Encode.string "Receiver"

        Partner ->
            Json.Encode.string "Partner"

        Resource ->
            Json.Encode.string "Resource"

        ResourceType ->
            Json.Encode.string "ResourceType"

        Promised ->
            Json.Encode.string "Promised"

        Called ->
            Json.Encode.string "Called"

        Fulfilled ->
            Json.Encode.string "Fulfilled"

        LeftToCall ->
            Json.Encode.string "LeftToCall"

        LeftToFulfil ->
            Json.Encode.string "LeftToFulfil"


followUpColumnDecoder : Json.Decode.Decoder FollowUpColumn
followUpColumnDecoder =
    Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "Due" ->
                        Json.Decode.succeed Due

                    "Contract" ->
                        Json.Decode.succeed Contract

                    "Provider" ->
                        Json.Decode.succeed Provider

                    "Receiver" ->
                        Json.Decode.succeed Receiver

                    "Partner" ->
                        Json.Decode.succeed Partner

                    "Resource" ->
                        Json.Decode.succeed Resource

                    "ResourceType" ->
                        Json.Decode.succeed ResourceType

                    "Promised" ->
                        Json.Decode.succeed Promised

                    "Called" ->
                        Json.Decode.succeed Called

                    "Fulfilled" ->
                        Json.Decode.succeed Fulfilled

                    "LeftToCall" ->
                        Json.Decode.succeed LeftToCall

                    "LeftToFulfil" ->
                        Json.Decode.succeed LeftToFulfil

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )
