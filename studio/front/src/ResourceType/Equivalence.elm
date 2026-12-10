module ResourceType.Equivalence exposing (compare, of_)

import Dict exposing (Dict)
import Ontology.ResourceType.Equivalence exposing (Equivalence)
import Prng.Uuid as Uuid exposing (Uuid)
import Time exposing (posixToMillis)


{-| One equivalence per pair of resource types and per instant it holds from:
said again, it corrects the factor. The port of `equivalenceKey`.
-}
compare : Equivalence -> String
compare e =
    Uuid.toString e.from ++ "-" ++ Uuid.toString e.to ++ "-" ++ String.fromInt (posixToMillis e.since)


{-| The equivalences that name a resource type, on either side since the
engine reads one both ways, oldest first.
-}
of_ : Uuid -> Dict String Equivalence -> List Equivalence
of_ uuid =
    Dict.values >> List.filter (\e -> e.from == uuid || e.to == uuid) >> List.sortBy (\e -> ( posixToMillis e.since, Uuid.toString e.from, Uuid.toString e.to ))
