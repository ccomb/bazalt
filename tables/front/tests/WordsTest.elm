module WordsTest exposing (suite)

import Expect
import Sheet exposing (Cell(..))
import Test exposing (Test, describe, test)
import Words


suite : Test
suite =
    describe "the language of the page"
        [ test "is the first it speaks of those asked for, whatever the country, and English when it speaks none" <|
            \_ ->
                [ [ "fr-CA", "en" ], [ "de-DE", "fr", "en" ], [ "FR" ], [ "de" ], [] ]
                    |> List.map (Words.spoken >> .code)
                    |> Expect.equal [ "fr", "fr", "fr", "en", "en" ]
        , test "counts in its own way" <|
            \_ ->
                [ Words.english, Words.french ]
                    |> List.map (\words -> List.map words.rows [ 0, 1, 2 ])
                    |> Expect.equal [ [ "0 rows", "1 row", "2 rows" ], [ "0 ligne", "1 ligne", "2 lignes" ] ]
        , test "writes the days and the amounts of the gateway in its own way" <|
            \_ ->
                [ OnDay "2026-06-20", InMonth "2026-06", Counts { amount = 569.25, unit = { id = "euro", name = "Euro" } } ]
                    |> List.map (Words.cell Words.french)
                    |> Expect.equal [ "20/06/2026", "06/2026", "569,25 Euro" ]
        , test "says who entered something and when, and only when if nobody was named" <|
            \_ ->
                [ Words.english, Words.french ]
                    |> List.concatMap (\words -> List.map (\who -> words.entered who { day = "2026-12-22", hour = "14:05" }) [ Just "Assistant", Nothing ])
                    |> Expect.equal [ "entered by Assistant, 2026-12-22 14:05", "entered 2026-12-22 14:05", "saisi par Assistant le 22/12/2026 à 14:05", "saisi le 22/12/2026 à 14:05" ]
        ]
