module Address exposing (asOf, onDay, reading)

{-| What the address of the page says: the table read after its `#`, with
after a `/` the contract a row opened it with, and after its `?` the day
every table is read as of. A link to a table only names what follows the
`#`, so the day stays from one table to the next.
-}

import Url exposing (Url)
import Url.Builder as Builder
import Url.Parser as Parser
import Url.Parser.Query as Query


{-| The day the tables are read as of, when it is not today.
-}
asOf : Url -> Maybe String
asOf url =
    Parser.parse (Parser.query (Query.string "as_of")) { url | path = "/" }
        |> Maybe.andThen identity
        |> Maybe.withDefault ""
        |> said


{-| What is written, nothing being none: no day is today, no table is all of them.
-}
said : String -> Maybe String
said written =
    if String.isEmpty written then
        Nothing

    else
        Just written


{-| What follows the `?` to read as of a day.
-}
on : Maybe String -> List Builder.QueryParameter
on day =
    day |> Maybe.map (Builder.string "as_of" >> List.singleton) |> Maybe.withDefault []


{-| What to ask the reading service for the table the address names.
-}
reading : Url -> Maybe String
reading url =
    url.fragment
        |> Maybe.andThen said
        |> Maybe.map
            (\table ->
                case String.split "/" table of
                    [ identifier, with ] ->
                        Builder.absolute [ "api", "tables", Url.percentEncode identifier ] (Builder.string "with" with :: on (asOf url))

                    _ ->
                        Builder.absolute [ "api", "tables", Url.percentEncode table ] (on (asOf url))
            )


{-| The same address read as of the day written, or as of today when none is.
-}
onDay : String -> Url -> String
onDay day url =
    Builder.custom Builder.Absolute [] (on (said day)) url.fragment
