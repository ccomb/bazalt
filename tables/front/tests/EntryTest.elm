module EntryTest exposing (suite)

import Entry exposing (What(..))
import Expect
import Json.Decode as Decode
import Test exposing (Test, describe, test)
import Time


{-| The answer of `list_statuses` a gateway gave for the fruit importer: an
assistant entered the invoice of a carrier, which counts already, and a
payment with no contract, which waits. What it entered between two other
agents is left out.
-}
answer : String
answer =
    """{"agent":{"id":"17f6a75f-0a98-5187-99b5-5103fec582a6","name":"Soleil Import"},"items":[{"contracts":[{"id":"b799ed5c-ee92-5abc-bce3-dd340231b037","name":"Fret de mars, Océan Transit"}],"counts":true,"entered_at":"2026-12-22T19:05:27Z","entered_by":{"id":"b98ec2a1-ef01-5dfe-90a0-d35f391bbf76","name":"Assistant"},"held_by":[],"id":"14721214-15f7-5622-aff2-0c2d4c23276d","kind":"commitment","moves":{"day":"2026-04-24","provider":{"id":"17f6a75f-0a98-5187-99b5-5103fec582a6","name":"Soleil Import"},"quantity":2000,"receiver":{"id":"2be5de3f-8d49-5bcb-a03a-102e8c514c82","name":"Océan Transit"},"resource_type":{"id":"77f15272-b086-59f2-a5cd-2634b223c5c9","name":"Euro"}},"name":"14721214-15f7-5622-aff2-0c2d4c23276d","status":"auto","type":{"id":"9742e5fc-6b5f-5b94-9d45-ef0fd2433d2b","name":"Money owed"}},{"contracts":[{"id":"b799ed5c-ee92-5abc-bce3-dd340231b037","name":"Fret de mars, Océan Transit"}],"counts":true,"entered_at":"2026-12-22T19:05:27Z","entered_by":{"id":"b98ec2a1-ef01-5dfe-90a0-d35f391bbf76","name":"Assistant"},"held_by":[],"id":"44fcdf57-a980-5550-b761-fbc9ca2ca9bf","kind":"event","moves":{"day":"2026-03-25","provider":{"id":"2be5de3f-8d49-5bcb-a03a-102e8c514c82","name":"Océan Transit"},"quantity":1,"receiver":{"id":"17f6a75f-0a98-5187-99b5-5103fec582a6","name":"Soleil Import"},"resource_type":{"id":"c53aca4c-c357-5472-b175-1197d1778f63","name":"Sea freight"}},"name":"44fcdf57-a980-5550-b761-fbc9ca2ca9bf","status":"auto","type":{"id":"c0d22608-3ea5-5ead-ac82-b48ee483beb9","name":"Freight carried"}},{"contracts":[{"id":"b799ed5c-ee92-5abc-bce3-dd340231b037","name":"Fret de mars, Océan Transit"}],"counts":true,"entered_at":"2026-12-22T19:05:27Z","entered_by":{"id":"b98ec2a1-ef01-5dfe-90a0-d35f391bbf76","name":"Assistant"},"held_by":[{"id":"44fcdf57-a980-5550-b761-fbc9ca2ca9bf","kind":"event","moves":{"day":"2026-03-25","provider":{"id":"2be5de3f-8d49-5bcb-a03a-102e8c514c82","name":"Océan Transit"},"quantity":1,"receiver":{"id":"17f6a75f-0a98-5187-99b5-5103fec582a6","name":"Soleil Import"},"resource_type":{"id":"c53aca4c-c357-5472-b175-1197d1778f63","name":"Sea freight"}},"type":{"id":"c0d22608-3ea5-5ead-ac82-b48ee483beb9","name":"Freight carried"}},{"id":"14721214-15f7-5622-aff2-0c2d4c23276d","kind":"commitment","moves":{"day":"2026-04-24","provider":{"id":"17f6a75f-0a98-5187-99b5-5103fec582a6","name":"Soleil Import"},"quantity":2000,"receiver":{"id":"2be5de3f-8d49-5bcb-a03a-102e8c514c82","name":"Océan Transit"},"resource_type":{"id":"77f15272-b086-59f2-a5cd-2634b223c5c9","name":"Euro"}},"type":{"id":"9742e5fc-6b5f-5b94-9d45-ef0fd2433d2b","name":"Money owed"}}],"id":"5fb9dd26-9f96-59de-9c90-eb47cada3fa6","kind":"commitment","moves":{"day":"2026-03-25","provider":{"id":"2be5de3f-8d49-5bcb-a03a-102e8c514c82","name":"Océan Transit"},"quantity":1,"receiver":{"id":"17f6a75f-0a98-5187-99b5-5103fec582a6","name":"Soleil Import"},"resource_type":{"id":"c53aca4c-c357-5472-b175-1197d1778f63","name":"Sea freight"}},"name":"5fb9dd26-9f96-59de-9c90-eb47cada3fa6","status":"auto","type":{"id":"b3ff5567-7c63-5ef9-988c-fcb8be9d5ec5","name":"Order of a service"}},{"contracts":[{"id":"b799ed5c-ee92-5abc-bce3-dd340231b037","name":"Fret de mars, Océan Transit"}],"counts":true,"entered_at":"2026-12-22T19:05:27Z","entered_by":{"id":"b98ec2a1-ef01-5dfe-90a0-d35f391bbf76","name":"Assistant"},"held_by":[{"id":"44fcdf57-a980-5550-b761-fbc9ca2ca9bf","kind":"event","moves":{"day":"2026-03-25","provider":{"id":"2be5de3f-8d49-5bcb-a03a-102e8c514c82","name":"Océan Transit"},"quantity":1,"receiver":{"id":"17f6a75f-0a98-5187-99b5-5103fec582a6","name":"Soleil Import"},"resource_type":{"id":"c53aca4c-c357-5472-b175-1197d1778f63","name":"Sea freight"}},"type":{"id":"c0d22608-3ea5-5ead-ac82-b48ee483beb9","name":"Freight carried"}}],"id":"b799ed5c-ee92-5abc-bce3-dd340231b037","kind":"contract","name":"Fret de mars, Océan Transit","status":"auto","type":{"id":"ef378d9c-77c2-52d5-a68e-3205afd40267","name":"No particular terms"}},{"contracts":[],"counts":false,"entered_at":"2026-12-22T19:05:27Z","entered_by":{"id":"b98ec2a1-ef01-5dfe-90a0-d35f391bbf76","name":"Assistant"},"held_by":[],"id":"c70a41a3-4bf4-5637-8117-2b11ebc453b6","kind":"event","moves":{"day":"2026-06-30","provider":{"id":"bab909a9-a43d-5298-891c-d31898169d45","name":"Givre et Fils"},"quantity":569.25,"receiver":{"id":"17f6a75f-0a98-5187-99b5-5103fec582a6","name":"Soleil Import"},"resource_type":{"id":"77f15272-b086-59f2-a5cd-2634b223c5c9","name":"Euro"}},"name":"c70a41a3-4bf4-5637-8117-2b11ebc453b6","status":"proposed","type":{"id":"4454c92b-d2ff-5529-a008-afb2afdccf27","name":"Payment"}}],"left_out":1,"problems":[]}"""


{-| An entry with nothing but what gathers it: its contracts, the day it is of
and the second it was entered at.
-}
entered : List String -> Maybe String -> Int -> Entry.Entry
entered contracts day second =
    let
        named name =
            { id = name, name = name }

        moving on =
            Happened { provider = named "a", receiver = named "b", lot = Nothing, unit = named "euro", quantity = Just 1, day = on }
    in
    { id = String.fromInt second
    , what = Maybe.map moving day |> Maybe.withDefault Agreed
    , type_ = named "type"
    , contracts = List.map named contracts
    , counts = True
    , by = Nothing
    , at = Time.millisToPosix (second * 1000)
    , heldBy = []
    }


suite : Test
suite =
    describe "what is to be checked"
        [ test "is read under its contract, the contract first and then day by day, with who entered it" <|
            \_ ->
                Decode.decodeString Entry.decoder answer
                    |> Result.map
                        (\entries ->
                            ( Entry.gathered entries.items
                                |> List.map
                                    (\group ->
                                        ( List.map .name group.contracts
                                        , List.map (\one -> ( one.type_.name, Entry.moves one |> Maybe.andThen .quantity, ( one.counts, Maybe.map .name one.by ) )) group.items
                                        )
                                    )
                                |> List.sortBy (Tuple.first >> String.concat)
                            , ( entries.agent.name, entries.leftOut )
                            )
                        )
                    |> Expect.equal
                        (Ok
                            ( [ ( [], [ ( "Payment", Just 569.25, ( False, Just "Assistant" ) ) ] )
                              , ( [ "Fret de mars, Océan Transit" ]
                                , [ ( "No particular terms", Nothing, ( True, Just "Assistant" ) )
                                  , ( "Freight carried", Just 1, ( True, Just "Assistant" ) )
                                  , ( "Order of a service", Just 1, ( True, Just "Assistant" ) )
                                  , ( "Money owed", Just 2000, ( True, Just "Assistant" ) )
                                  ]
                                )
                              ]
                            , ( "Soleil Import", 1 )
                            )
                        )
        , test "says what is to be refused before it: an order is held by the freight carried for it and by the money owed in return" <|
            \_ ->
                Decode.decodeString Entry.decoder answer
                    |> Result.map (.items >> List.filterMap (\one -> onlyHeld one) >> List.sortBy Tuple.first)
                    |> Expect.equal
                        (Ok
                            [ ( "No particular terms", [ ( "Freight carried", Just "2026-03-25" ) ] )
                            , ( "Order of a service", [ ( "Freight carried", Just "2026-03-25" ), ( "Money owed", Just "2026-04-24" ) ] )
                            ]
                        )
        , test "comes with the contract last entered in first, and what belongs to two contracts apart from each" <|
            \_ ->
                [ entered [ "may" ] (Just "2026-05-02") 10, entered [ "may", "june" ] (Just "2026-06-30") 20, entered [ "june" ] Nothing 5, entered [ "may" ] Nothing 30 ]
                    |> Entry.gathered
                    |> List.map (\group -> ( List.map .name group.contracts, List.length group.items ))
                    |> Expect.equal [ ( [ "may" ], 2 ), ( [ "may", "june" ], 1 ), ( [ "june" ], 1 ) ]
        , test "says when it was entered at the hour of its reader, whose day may be the next one" <|
            \_ ->
                Entry.moment (Time.customZone 60 []) (Time.millisToPosix 1797982200000)
                    |> Expect.equal { day = "2026-12-23", hour = "00:30" }
        ]


onlyHeld : Entry.Entry -> Maybe ( String, List ( String, Maybe String ) )
onlyHeld one =
    if List.isEmpty one.heldBy then
        Nothing

    else
        Just ( one.type_.name, List.map (\holder -> ( holder.type_.name, Entry.moves holder |> Maybe.map .day )) one.heldBy )
