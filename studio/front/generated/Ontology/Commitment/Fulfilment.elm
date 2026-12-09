module Ontology.Commitment.Fulfilment exposing
    ( Fulfilment
    , fulfilmentDecoder
    , fulfilmentEncoder
    )

import Json.Decode
import Json.Decode.Pipeline
import Json.Encode
import Ontology.Prim
import Prng.Uuid


type alias Fulfilment =
    { event : Prng.Uuid.Uuid
    , commitment : Prng.Uuid.Uuid
    , qty : Ontology.Prim.Rational
    }


fulfilmentEncoder : Fulfilment -> Json.Encode.Value
fulfilmentEncoder a =
    Json.Encode.object
        [ ( "event", Prng.Uuid.encode a.event )
        , ( "commitment", Prng.Uuid.encode a.commitment )
        , ( "qty", Ontology.Prim.rationalEncoder a.qty )
        ]


fulfilmentDecoder : Json.Decode.Decoder Fulfilment
fulfilmentDecoder =
    Json.Decode.succeed Fulfilment
        |> Json.Decode.Pipeline.required "event" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "commitment" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "qty" Ontology.Prim.rationalDecoder
