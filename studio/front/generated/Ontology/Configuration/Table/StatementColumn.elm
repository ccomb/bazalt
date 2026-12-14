module Ontology.Configuration.Table.StatementColumn exposing
    ( StatementColumn(..)
    , statementColumnDecoder
    , statementColumnEncoder
    )

import Json.Decode
import Json.Encode


type StatementColumn
    = Provider
    | Receiver
    | Partner
    | ResourceType
    | Promised
    | Settled
    | Remaining
    | Unpromised


statementColumnEncoder : StatementColumn -> Json.Encode.Value
statementColumnEncoder a =
    case a of
        Provider ->
            Json.Encode.string "Provider"

        Receiver ->
            Json.Encode.string "Receiver"

        Partner ->
            Json.Encode.string "Partner"

        ResourceType ->
            Json.Encode.string "ResourceType"

        Promised ->
            Json.Encode.string "Promised"

        Settled ->
            Json.Encode.string "Settled"

        Remaining ->
            Json.Encode.string "Remaining"

        Unpromised ->
            Json.Encode.string "Unpromised"


statementColumnDecoder : Json.Decode.Decoder StatementColumn
statementColumnDecoder =
    Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "Provider" ->
                        Json.Decode.succeed Provider

                    "Receiver" ->
                        Json.Decode.succeed Receiver

                    "Partner" ->
                        Json.Decode.succeed Partner

                    "ResourceType" ->
                        Json.Decode.succeed ResourceType

                    "Promised" ->
                        Json.Decode.succeed Promised

                    "Settled" ->
                        Json.Decode.succeed Settled

                    "Remaining" ->
                        Json.Decode.succeed Remaining

                    "Unpromised" ->
                        Json.Decode.succeed Unpromised

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )
