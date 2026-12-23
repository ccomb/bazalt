module AnswerTest exposing (suite)

import Answer exposing (Answer(..), Step(..))
import Expect
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "the answers of a person"
        [ test "go one at a time, in their order, then the list is to be read again" <|
            \_ ->
                let
                    first =
                        Answer.given [ ( Yes, "contract" ), ( Yes, "order" ) ] Idle
                in
                [ first, Answer.taken first, Answer.taken (Answer.taken first) ]
                    |> Expect.equal [ Giving ( Yes, "contract" ) [ ( Yes, "order" ) ], Giving ( Yes, "order" ) [], Reading ]
        , test "are not taken while others are on their way, nor before the list is read again" <|
            \_ ->
                [ Giving ( Yes, "order" ) [], Reading ]
                    |> List.map (Answer.given [ ( No, "contract" ) ])
                    |> Expect.equal [ Giving ( Yes, "order" ) [], Reading ]
        , test "have each their address" <|
            \_ ->
                [ ( Yes, "a" ), ( No, "a" ) ]
                    |> List.map Answer.address
                    |> Expect.equal [ "/api/to-check/a/yes", "/api/to-check/a/no" ]
        ]
