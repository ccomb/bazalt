module Ontology.ResourceType.Equivalence exposing
    ( Equivalence
    , equivalenceDecoder
    , equivalenceEncoder
    )

import Json.Decode
import Json.Decode.Pipeline
import Json.Encode
import Ontology.Prim
import Prng.Uuid
import Time


type alias Equivalence =
    { from : Prng.Uuid.Uuid
    , to : Prng.Uuid.Uuid
    , factor : Ontology.Prim.Rational
    , since : Time.Posix
    }


equivalenceEncoder : Equivalence -> Json.Encode.Value
equivalenceEncoder a =
    Json.Encode.object
        [ ( "from", Prng.Uuid.encode a.from )
        , ( "to", Prng.Uuid.encode a.to )
        , ( "factor", Ontology.Prim.rationalEncoder a.factor )
        , ( "since", Ontology.Prim.posixEncoder a.since )
        ]


equivalenceDecoder : Json.Decode.Decoder Equivalence
equivalenceDecoder =
    Json.Decode.succeed Equivalence
        |> Json.Decode.Pipeline.required "from" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "to" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "factor" Ontology.Prim.rationalDecoder
        |> Json.Decode.Pipeline.required "since" Ontology.Prim.posixDecoder
