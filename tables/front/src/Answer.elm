module Answer exposing (Answer(..), Given, Step(..), address, busy, given, taken, unlessBusy)

{-| The yes and the no a person gives to what an assistant entered: one at a
time, since each is checked against those before it.
-}


type Answer
    = Yes
    | No


{-| An answer, and the item it is given to.
-}
type alias Given =
    ( Answer, String )


type Step
    = Idle
      -- a no undoes what was entered, and the page cannot take it back: it is asked for twice
    | Doubting String
      -- the answer on its way, then those that follow it
    | Giving Given (List Given)
      -- every answer is given: the list is read again before another can be
    | Reading


{-| The first of those answers on its way, unless others already are.
-}
given : List Given -> Step -> Step
given answers step =
    case answers of
        first :: others ->
            unlessBusy (Giving first others) step

        [] ->
            step


{-| A click can come before the page shows that answers are on their way: it
does not take the place of those.
-}
unlessBusy : Step -> Step -> Step
unlessBusy next step =
    if busy step then
        step

    else
        next


busy : Step -> Bool
busy step =
    case step of
        Giving _ _ ->
            True

        Reading ->
            True

        Idle ->
            False

        Doubting _ ->
            False


{-| The step after the engine took an answer.
-}
taken : Step -> Step
taken step =
    case step of
        Giving _ (next :: others) ->
            Giving next others

        Giving _ [] ->
            Reading

        Idle ->
            Reading

        Doubting _ ->
            Reading

        Reading ->
            Reading


address : Given -> String
address ( answer, item ) =
    "/api/to-check/"
        ++ item
        ++ (case answer of
                Yes ->
                    "/yes"

                No ->
                    "/no"
           )
