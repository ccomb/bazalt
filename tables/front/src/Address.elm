module Address exposing (asOf, language, onDay, reading, speaking)

{-| What the address of the page says: the table read after its `#`, with
after a `/` the contract a row opened it with, and after its `?` the day
every table is read as of and the language its reader chose. A link to a
table only names what follows the `#`, so both stay from one table to the next.
-}

import Url exposing (Url)
import Url.Builder as Builder
import Url.Parser as Parser
import Url.Parser.Query as Query


{-| The day the tables are read as of, when it is not today.
-}
asOf : Url -> Maybe String
asOf =
    given "as_of"


{-| The language the page speaks, when its reader chose one.
-}
language : Url -> Maybe String
language =
    given "lang"


given : String -> Url -> Maybe String
given name url =
    Parser.parse (Parser.query (Query.string name)) { url | path = "/" }
        |> Maybe.andThen identity
        |> Maybe.withDefault ""
        |> said


{-| What is written, nothing being none: no day is today, no
table is all of them, no language is that of the browser.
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
on =
    parameter "as_of"


parameter : String -> Maybe String -> List Builder.QueryParameter
parameter name =
    Maybe.map (Builder.string name >> List.singleton) >> Maybe.withDefault []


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
    Builder.custom Builder.Absolute [] (on (said day) ++ parameter "lang" (language url)) url.fragment


{-| The same address in another language.
-}
speaking : String -> Url -> String
speaking code url =
    Builder.custom Builder.Absolute [] (on (asOf url) ++ parameter "lang" (Just code)) url.fragment
