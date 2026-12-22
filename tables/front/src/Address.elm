module Address exposing (Page(..), asOf, language, onDay, page, speaking, table, toCheck)

{-| What the address of the page says. After its `#`, what is shown: a table,
with after a `/` the contract a row opened it with, or what is to be checked.
After its `?`, the day every table is read as of and the language its reader
chose. A link only names what follows the `#`, so both stay from one table to
the next.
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


{-| What the page shows. A table comes with what to ask the reading service for it.
-}
type Page
    = Glance
    | Checking
    | Opened String


page : Url -> Page
page url =
    case url.fragment |> Maybe.andThen said of
        Nothing ->
            Glance

        Just named ->
            if named == toCheck then
                Checking

            else
                Opened (table named url)


{-| What names the page of what is to be checked, where another one names its
table: the identifier of a table is never this.
-}
toCheck : String
toCheck =
    "to-check"


{-| What to ask the reading service for a table, as of the day of the address.
-}
table : String -> Url -> String
table named url =
    case String.split "/" named of
        [ identifier, with ] ->
            Builder.absolute [ "api", "tables", Url.percentEncode identifier ] (Builder.string "with" with :: on (asOf url))

        _ ->
            Builder.absolute [ "api", "tables", Url.percentEncode named ] (on (asOf url))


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
