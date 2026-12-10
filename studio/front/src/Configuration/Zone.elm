module Configuration.Zone exposing (all, compare, orElse, toDesc)

import Ontology.Configuration.Zone exposing (Zone(..))


all : List Zone
all =
    [ SmallcardZone, MenuZone ]


orElse : Zone -> Maybe Zone
orElse zone =
    -- the zone whose display serves when none is configured for this one
    case zone of
        SmallcardZone ->
            Nothing

        MenuZone ->
            Just SmallcardZone


toString : Zone -> String
toString zone =
    case zone of
        SmallcardZone ->
            "SmallcardZone"

        MenuZone ->
            "MenuZone"


toDesc : Zone -> String
toDesc zone =
    case zone of
        SmallcardZone ->
            "Smallcard Title"

        MenuZone ->
            "Menu Title"


compare : Zone -> String
compare =
    toString
