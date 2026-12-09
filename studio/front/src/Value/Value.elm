module Value.Value exposing (compare, fromUuid, getByUuid, latest)

import Dict exposing (Dict)
import Ontology.Value.Value exposing (Value)
import Prng.Uuid as Uuid exposing (Uuid)
import Time
import Type


compare : Value -> String
compare v =
    Type.compare v.what ++ "/" ++ Uuid.toString v.for ++ "/" ++ v.name


latest : Value -> Maybe Value -> Maybe Value
latest v held =
    -- the studio keeps one value per name and per item: the one that holds from the latest instant
    case held of
        Just h ->
            Just
                (if Time.posixToMillis v.since >= Time.posixToMillis h.since then
                    v

                 else
                    h
                )

        Nothing ->
            Just v


fromUuid : Uuid -> Dict String Value -> Dict String Value
fromUuid uuid =
    -- TODO rename to filterUuid
    Dict.filter (\_ v -> uuid == v.for)


getByUuid : Uuid -> Dict String Value -> Result String Value
getByUuid uuid all =
    fromUuid uuid all
        |> Dict.values
        |> List.head
        |> Result.fromMaybe "Missing value"
