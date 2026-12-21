module Ontology.Metadata exposing
    ( Metadata
    , metadataDecoder
    , metadataEncoder
    )

import Json.Decode
import Json.Decode.Pipeline
import Json.Encode
import Maybe.Extra
import Ontology.MessageFlow
import Ontology.Prim
import Ontology.Service
import Ontology.Status
import Prng.Uuid
import Time


type alias Metadata =
    { uuid : Prng.Uuid.Uuid
    , when : Time.Posix
    , from : List Ontology.Service.Service
    , flow : Ontology.MessageFlow.MessageFlow
    , author : Maybe Prng.Uuid.Uuid
    , status : Maybe Ontology.Status.Born
    }


metadataEncoder : Metadata -> Json.Encode.Value
metadataEncoder a =
    Json.Encode.object
        [ ( "uuid", Prng.Uuid.encode a.uuid )
        , ( "when", Ontology.Prim.posixEncoder a.when )
        , ( "from", Json.Encode.list Ontology.Service.serviceEncoder a.from )
        , ( "flow", Ontology.MessageFlow.messageFlowEncoder a.flow )
        , ( "author", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.author )
        , ( "status", Maybe.Extra.unwrap Json.Encode.null Ontology.Status.bornEncoder a.status )
        ]


metadataDecoder : Json.Decode.Decoder Metadata
metadataDecoder =
    Json.Decode.succeed Metadata
        |> Json.Decode.Pipeline.required "uuid" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "when" Ontology.Prim.posixDecoder
        |> Json.Decode.Pipeline.required "from" (Json.Decode.list Ontology.Service.serviceDecoder)
        |> Json.Decode.Pipeline.required "flow" Ontology.MessageFlow.messageFlowDecoder
        |> Json.Decode.Pipeline.required "author" (Json.Decode.nullable Prng.Uuid.decoder)
        |> Json.Decode.Pipeline.required "status" (Json.Decode.nullable Ontology.Status.bornDecoder)
