module AddressTest exposing (suite)

import Address
import Expect
import Test exposing (Test, describe, test)
import Url exposing (Url)


at : String -> Maybe Url
at rest =
    Url.fromString ("http://localhost:8083/" ++ rest)


suite : Test
suite =
    describe "the address of the page"
        [ test "names no reading when it names no table" <|
            \_ -> at "?as_of=2026-05-31" |> Maybe.map Address.page |> Expect.equal (Just Address.Glance)
        , test "names no reading when nothing follows its #, as in the link to all the tables" <|
            \_ -> [ at "#", at "?as_of=2026-05-31#" ] |> List.map (Maybe.map Address.page) |> Expect.equal [ Just Address.Glance, Just Address.Glance ]
        , test "reads a table as of today when it gives no day" <|
            \_ -> at "#t1" |> Maybe.map Address.page |> Expect.equal (Just (Address.Opened "/api/tables/t1"))
        , test "reads a table as of the day it gives" <|
            \_ -> at "?as_of=2026-05-31#t1" |> Maybe.map Address.page |> Expect.equal (Just (Address.Opened "/api/tables/t1?as_of=2026-05-31"))
        , test "reads a table a row opened with its contract, as of the same day" <|
            \_ -> at "?as_of=2026-05-31#t1/c1" |> Maybe.map Address.page |> Expect.equal (Just (Address.Opened "/api/tables/t1?with=c1&as_of=2026-05-31"))
        , test "shows what is to be checked, whatever the day" <|
            \_ -> at "?as_of=2026-05-31#to-check" |> Maybe.map Address.page |> Expect.equal (Just Address.Checking)
        , test "takes an empty day for today" <|
            \_ -> at "?as_of=#t1" |> Maybe.andThen Address.asOf |> Expect.equal Nothing
        , test "does not take a day written after the table for a day to read as of" <|
            \_ -> at "#t1?as_of=2026-03-01" |> Maybe.map Address.page |> Expect.equal (Just (Address.Opened "/api/tables/t1%3Fas_of%3D2026-03-01"))
        , test "moves to another day and keeps the table read" <|
            \_ -> at "?as_of=2026-05-31#t1/c1" |> Maybe.map (Address.onDay "2026-06-30") |> Expect.equal (Just "/?as_of=2026-06-30#t1/c1")
        , test "comes back to today and keeps the table read" <|
            \_ -> at "?as_of=2026-05-31#t1" |> Maybe.map (Address.onDay "") |> Expect.equal (Just "/#t1")
        , test "speaks another language and keeps the table and the day" <|
            \_ -> at "?as_of=2026-05-31#t1/c1" |> Maybe.map (Address.speaking "fr") |> Expect.equal (Just "/?as_of=2026-05-31&lang=fr#t1/c1")
        , test "moves to another day and keeps the language" <|
            \_ -> at "?lang=fr#t1" |> Maybe.map (Address.onDay "2026-06-30") |> Expect.equal (Just "/?as_of=2026-06-30&lang=fr#t1")
        , test "asks nothing of the reading service in a language" <|
            \_ -> at "?lang=fr#t1" |> Maybe.map Address.page |> Expect.equal (Just (Address.Opened "/api/tables/t1"))
        ]
