module Expression.Unary exposing (all, eval, toShortString, toString)

import Expression.Rational as R exposing (Rational)
import Ontology.Expression.Unary exposing (Operator(..))


eval : Operator -> Rational -> Result String Rational
eval op n =
    case op of
        Neg ->
            Ok (R.neg n)

        Inv ->
            Ok (R.inv n)

        Round r ->
            if n.denominator == 0 then
                Err "The expression divides by zero."

            else
                R.roundTo r.step n |> Result.fromMaybe "The expression rounds to a step that is not above zero."


toString : Operator -> String
toString o =
    case o of
        Neg ->
            "Neg"

        Inv ->
            "Inv"

        Round r ->
            "Round to " ++ R.toString r.step


toShortString : Operator -> String
toShortString o =
    case o of
        Neg ->
            " - "

        Inv ->
            "1 / "

        Round r ->
            "rounded to " ++ R.toString r.step ++ ": "


{-| The operators the editor offers: a quantity is rounded to the unit or to the cent.
-}
all : List Operator
all =
    [ Neg, Inv, Round { step = R.one }, Round { step = { numerator = 1, denominator = 100 } } ]
