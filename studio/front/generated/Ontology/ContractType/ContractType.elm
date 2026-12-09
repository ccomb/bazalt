module Ontology.ContractType.ContractType exposing
    ( ContractType
    , contractTypeDecoder
    , contractTypeEncoder
    )

import Json.Decode
import Json.Decode.Pipeline
import Json.Encode
import Maybe.Extra
import Ontology.ContractType.Term
import Ontology.Hierarchy.Type
import Prng.Uuid


type alias ContractType =
    { what : Ontology.Hierarchy.Type.Type
    , uuid : Prng.Uuid.Uuid
    , parent : Maybe Prng.Uuid.Uuid
    , terms : List Ontology.ContractType.Term.Term
    , reach : Ontology.ContractType.Term.Reach
    }


contractTypeEncoder : ContractType -> Json.Encode.Value
contractTypeEncoder a =
    Json.Encode.object
        [ ( "what", Ontology.Hierarchy.Type.typeEncoder a.what )
        , ( "uuid", Prng.Uuid.encode a.uuid )
        , ( "parent", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.parent )
        , ( "terms", Json.Encode.list Ontology.ContractType.Term.termEncoder a.terms )
        , ( "reach", Ontology.ContractType.Term.reachEncoder a.reach )
        ]


contractTypeDecoder : Json.Decode.Decoder ContractType
contractTypeDecoder =
    Json.Decode.succeed ContractType
        |> Json.Decode.Pipeline.required "what" Ontology.Hierarchy.Type.typeDecoder
        |> Json.Decode.Pipeline.required "uuid" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "parent" (Json.Decode.nullable Prng.Uuid.decoder)
        |> Json.Decode.Pipeline.required "terms" (Json.Decode.list Ontology.ContractType.Term.termDecoder)
        |> Json.Decode.Pipeline.required "reach" Ontology.ContractType.Term.reachDecoder
