module Ontology.Service exposing
    ( Service(..)
    , serviceDecoder
    , serviceEncoder
    )

import Json.Decode
import Json.Encode


type Service
    = Front
    | Studio
    | Dumb
    | Store
    | Ident
    | Gateway
    | Rules


serviceEncoder : Service -> Json.Encode.Value
serviceEncoder a =
    case a of
        Front ->
            Json.Encode.string "Front"

        Studio ->
            Json.Encode.string "Studio"

        Dumb ->
            Json.Encode.string "Dumb"

        Store ->
            Json.Encode.string "Store"

        Ident ->
            Json.Encode.string "Ident"

        Gateway ->
            Json.Encode.string "Gateway"

        Rules ->
            Json.Encode.string "Rules"


serviceDecoder : Json.Decode.Decoder Service
serviceDecoder =
    Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "Front" ->
                        Json.Decode.succeed Front

                    "Studio" ->
                        Json.Decode.succeed Studio

                    "Dumb" ->
                        Json.Decode.succeed Dumb

                    "Store" ->
                        Json.Decode.succeed Store

                    "Ident" ->
                        Json.Decode.succeed Ident

                    "Gateway" ->
                        Json.Decode.succeed Gateway

                    "Rules" ->
                        Json.Decode.succeed Rules

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )
