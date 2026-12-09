module Group.Link exposing (compare, fromStart)

import Ontology.Group.Link exposing (Link)
import Ontology.Type exposing (Type)
import Prng.Uuid as Uuid exposing (Uuid)
import Time


compare : Link -> String
compare link =
    Uuid.toString link.groupable ++ ":" ++ Uuid.toString link.group


fromStart : Type -> Uuid -> Uuid -> Link
fromStart what groupable group =
    -- a link the studio writes holds from the beginning
    Link what groupable group (Time.millisToPosix 0)
