module Commitment.Fulfilment exposing (compare)

import Ontology.Commitment.Fulfilment exposing (Fulfilment)
import Prng.Uuid as Uuid


{-| One fulfilment per event and commitment: said again, it corrects the
quantity. The port of `fulfilmentKey`.
-}
compare : Fulfilment -> String
compare f =
    Uuid.toString f.event ++ "-" ++ Uuid.toString f.commitment
