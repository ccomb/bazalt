module Ontology.Configuration.Table.MovementColumn exposing
    ( MovementColumn(..)
    , movementColumnDecoder
    , movementColumnEncoder
    )

import Json.Decode
import Json.Encode


type MovementColumn
    = ResourceType
    | Received
    | Provided


movementColumnEncoder : MovementColumn -> Json.Encode.Value
movementColumnEncoder a =
    case a of
        ResourceType ->
            Json.Encode.string "ResourceType"

        Received ->
            Json.Encode.string "Received"

        Provided ->
            Json.Encode.string "Provided"


movementColumnDecoder : Json.Decode.Decoder MovementColumn
movementColumnDecoder =
    Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "ResourceType" ->
                        Json.Decode.succeed ResourceType

                    "Received" ->
                        Json.Decode.succeed Received

                    "Provided" ->
                        Json.Decode.succeed Provided

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )
