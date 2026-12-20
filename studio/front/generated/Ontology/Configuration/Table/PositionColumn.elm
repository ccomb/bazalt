module Ontology.Configuration.Table.PositionColumn exposing
    ( PositionColumn(..)
    , positionColumnDecoder
    , positionColumnEncoder
    )

import Json.Decode
import Json.Encode


type PositionColumn
    = Month
    | ResourceType
    | Owes
    | IsOwed
    | Balance


positionColumnEncoder : PositionColumn -> Json.Encode.Value
positionColumnEncoder a =
    case a of
        Month ->
            Json.Encode.string "Month"

        ResourceType ->
            Json.Encode.string "ResourceType"

        Owes ->
            Json.Encode.string "Owes"

        IsOwed ->
            Json.Encode.string "IsOwed"

        Balance ->
            Json.Encode.string "Balance"


positionColumnDecoder : Json.Decode.Decoder PositionColumn
positionColumnDecoder =
    Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "Month" ->
                        Json.Decode.succeed Month

                    "ResourceType" ->
                        Json.Decode.succeed ResourceType

                    "Owes" ->
                        Json.Decode.succeed Owes

                    "IsOwed" ->
                        Json.Decode.succeed IsOwed

                    "Balance" ->
                        Json.Decode.succeed Balance

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )
