module Tests exposing (rounding)

import Expect
import Expression.Rational as R
import Expression.Unary as U
import Ontology.Expression.Unary exposing (Operator(..))
import Test exposing (Test, describe, test)


{-| The studio computes what the engine computes: the first cases are those
of the engine's tests (`rea/test/EvalSpec.hs`). The others are the studio's
own: a fraction written with a negative lower part, a count of steps beyond
32 bits, and a quantity that divides by zero, none of which the engine's
numbers can hold or get wrong.
-}
rounding : Test
rounding =
    let
        of_ n d =
            { numerator = n, denominator = d }

        to step quantity expected =
            test (R.toString quantity ++ " to " ++ R.toString step) <|
                \_ -> Expect.equal (R.roundTo step quantity) expected
    in
    describe "rounding to a step"
        [ to R.one (of_ 405 2) (Just (of_ 203 1))
        , to R.one (of_ 20249 100) (Just (of_ 202 1))
        , to R.one (of_ -405 2) (Just (of_ -203 1))
        , to R.one (of_ 405 -2) (Just (of_ -203 1))
        , to (of_ 1 100) (of_ 1 3) (Just (of_ 33 100))
        , to (of_ 5 1) (of_ 12 1) (Just (of_ 10 1))

        -- more steps than 32 bits count: (//) would wrap to a negative number
        , to (of_ 1 100) (of_ 25000000 1) (Just (of_ 2500000000 100))
        , to (of_ 0 1) (of_ 12 1) Nothing
        , to (of_ -1 1) (of_ 12 1) Nothing
        , test "a quantity that divides by zero is not blamed on the step" <|
            \_ -> Expect.equal (U.eval (Round { step = R.one }) (R.inv (of_ 0 1))) (Err "The expression divides by zero.")
        ]
