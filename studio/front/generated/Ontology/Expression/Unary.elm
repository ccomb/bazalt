module Ontology.Expression.Unary exposing
    ( Operator(..)
    , operatorDecoder
    , operatorEncoder
    )

import Json.Decode
import Json.Decode.Pipeline
import Json.Encode
import Ontology.Prim


type Operator
    = Neg
    | Inv
    | Round { step : Ontology.Prim.Rational }


operatorEncoder : Operator -> Json.Encode.Value
operatorEncoder a =
    case a of
        Neg ->
            Json.Encode.object [ ( "type", Json.Encode.string "Neg" ) ]

        Inv ->
            Json.Encode.object [ ( "type", Json.Encode.string "Inv" ) ]

        Round b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "Round" )
                , ( "step", Ontology.Prim.rationalEncoder b.step )
                ]


operatorDecoder : Json.Decode.Decoder Operator
operatorDecoder =
    Json.Decode.field "type" Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "Neg" ->
                        Json.Decode.succeed Neg

                    "Inv" ->
                        Json.Decode.succeed Inv

                    "Round" ->
                        Json.Decode.map Round
                            (Json.Decode.succeed (\b -> { step = b })
                                |> Json.Decode.Pipeline.required "step" Ontology.Prim.rationalDecoder
                            )

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )
