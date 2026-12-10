module Ontology.Expression.Unary exposing
    ( Operator(..)
    , Way(..)
    , operatorDecoder
    , operatorEncoder
    , wayDecoder
    , wayEncoder
    )

import Json.Decode
import Json.Decode.Pipeline
import Json.Encode
import Ontology.Prim


type Operator
    = Neg
    | Inv
    | Round { step : Ontology.Prim.Rational, way : Way }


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
                , ( "way", wayEncoder b.way )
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
                            (Json.Decode.succeed
                                (\b c ->
                                    { step = b
                                    , way = c
                                    }
                                )
                                |> Json.Decode.Pipeline.required "step" Ontology.Prim.rationalDecoder
                                |> Json.Decode.Pipeline.required "way" wayDecoder
                            )

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )


type Way
    = Nearest
    | Up
    | Down


wayEncoder : Way -> Json.Encode.Value
wayEncoder a =
    case a of
        Nearest ->
            Json.Encode.string "Nearest"

        Up ->
            Json.Encode.string "Up"

        Down ->
            Json.Encode.string "Down"


wayDecoder : Json.Decode.Decoder Way
wayDecoder =
    Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "Nearest" ->
                        Json.Decode.succeed Nearest

                    "Up" ->
                        Json.Decode.succeed Up

                    "Down" ->
                        Json.Decode.succeed Down

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )
