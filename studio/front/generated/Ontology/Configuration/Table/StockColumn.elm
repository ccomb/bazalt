module Ontology.Configuration.Table.StockColumn exposing
    ( StockColumn(..)
    , stockColumnDecoder
    , stockColumnEncoder
    )

import Json.Decode
import Json.Encode


type StockColumn
    = Resource
    | ResourceType
    | Owns
    | Holds


stockColumnEncoder : StockColumn -> Json.Encode.Value
stockColumnEncoder a =
    case a of
        Resource ->
            Json.Encode.string "Resource"

        ResourceType ->
            Json.Encode.string "ResourceType"

        Owns ->
            Json.Encode.string "Owns"

        Holds ->
            Json.Encode.string "Holds"


stockColumnDecoder : Json.Decode.Decoder StockColumn
stockColumnDecoder =
    Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "Resource" ->
                        Json.Decode.succeed Resource

                    "ResourceType" ->
                        Json.Decode.succeed ResourceType

                    "Owns" ->
                        Json.Decode.succeed Owns

                    "Holds" ->
                        Json.Decode.succeed Holds

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )
