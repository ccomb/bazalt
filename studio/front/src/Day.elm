module Day exposing (DayInput, fromIso, input, toIso)

{-| A day as the journal dates a fact said by its day alone: the instant that
day starts, as the gateway writes it. Typed and shown as 2026-03-14.
-}

import Date
import Element exposing (Element, htmlAttribute, px, text, width)
import Element.Background as Background
import Element.Input as Input
import Html.Attributes as Attr
import Time exposing (Posix, millisToPosix, utc)
import View.Style exposing (color)


type alias DayInput =
    String


fromIso : DayInput -> Result String Posix
fromIso s =
    -- only a whole day: the other ISO forms name a week or a day of the year
    if List.map String.length (String.split "-" s) == [ 4, 2, 2 ] && String.all (\c -> Char.isDigit c || c == '-') s then
        Date.fromIsoString s
            |> Result.map (\d -> millisToPosix ((Date.toRataDie d - 719163) * 86400000))
            |> Result.mapError (always "A day is written as 2026-03-14")

    else
        Err "A day is written as 2026-03-14"


toIso : Posix -> String
toIso =
    Date.fromPosix utc >> Date.toIsoString


input : String -> (DayInput -> msg) -> DayInput -> Element msg
input strid onInput day =
    Input.text
        [ width (px 140)
        , htmlAttribute (Attr.id strid)
        , Background.color
            (if day == "" || fromIso day /= Err "A day is written as 2026-03-14" then
                color.content.background

             else
                color.item.warning
            )
        ]
        { onChange = onInput
        , text = day
        , placeholder = Just (Input.placeholder [] (text "2026-03-14"))
        , label = Input.labelHidden "day"
        }
