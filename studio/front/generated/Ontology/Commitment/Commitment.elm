module Ontology.Commitment.Commitment exposing
    ( Commitment
    , commitmentDecoder
    , commitmentEncoder
    )

import Json.Decode
import Json.Decode.Pipeline
import Json.Encode
import Maybe.Extra
import Ontology.Expression
import Ontology.Flow
import Ontology.Prim
import Ontology.Typed.Type
import Prng.Uuid
import Time


type alias Commitment =
    { what : Ontology.Typed.Type.Type
    , uuid : Prng.Uuid.Uuid
    , when : Time.Posix
    , agreed : Time.Posix
    , qty : Ontology.Expression.Expression
    , type_ : Prng.Uuid.Uuid
    , provider : Prng.Uuid.Uuid
    , receiver : Prng.Uuid.Uuid
    , flow : Ontology.Flow.Flow
    , contract : Maybe Prng.Uuid.Uuid
    , inReturnFor : Maybe Prng.Uuid.Uuid
    , within : Maybe Prng.Uuid.Uuid
    }


commitmentEncoder : Commitment -> Json.Encode.Value
commitmentEncoder a =
    Json.Encode.object
        [ ( "what", Ontology.Typed.Type.typeEncoder a.what )
        , ( "uuid", Prng.Uuid.encode a.uuid )
        , ( "when", Ontology.Prim.posixEncoder a.when )
        , ( "agreed", Ontology.Prim.posixEncoder a.agreed )
        , ( "qty", Ontology.Expression.expressionEncoder a.qty )
        , ( "type_", Prng.Uuid.encode a.type_ )
        , ( "provider", Prng.Uuid.encode a.provider )
        , ( "receiver", Prng.Uuid.encode a.receiver )
        , ( "flow", Ontology.Flow.flowEncoder a.flow )
        , ( "contract", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.contract )
        , ( "inReturnFor", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.inReturnFor )
        , ( "within", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.within )
        ]


commitmentDecoder : Json.Decode.Decoder Commitment
commitmentDecoder =
    Json.Decode.succeed Commitment
        |> Json.Decode.Pipeline.required "what" Ontology.Typed.Type.typeDecoder
        |> Json.Decode.Pipeline.required "uuid" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "when" Ontology.Prim.posixDecoder
        |> Json.Decode.Pipeline.required "agreed" Ontology.Prim.posixDecoder
        |> Json.Decode.Pipeline.required "qty" Ontology.Expression.expressionDecoder
        |> Json.Decode.Pipeline.required "type_" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "provider" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "receiver" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "flow" Ontology.Flow.flowDecoder
        |> Json.Decode.Pipeline.required "contract" (Json.Decode.nullable Prng.Uuid.decoder)
        |> Json.Decode.Pipeline.required "inReturnFor" (Json.Decode.nullable Prng.Uuid.decoder)
        |> Json.Decode.Pipeline.required "within" (Json.Decode.nullable Prng.Uuid.decoder)
