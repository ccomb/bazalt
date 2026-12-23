module Entry exposing (Entries, Entry, Gathered, Holder, Moves, What(..), decoder, gathered, moment, moves)

{-| What an assistant entered and no person has answered yet, as the gateway
answers `list_statuses`, gathered as a person checks it: by contract.
-}

import Dict
import Iso8601
import Json.Decode as Decode exposing (Decoder)
import Sheet exposing (Ref)
import Time


{-| What concerns the agent of the page, and how many entries only concern others.
-}
type alias Entries =
    { agent : Ref
    , items : List Entry
    , leftOut : Int
    , problems : List String
    }


{-| An entry counts already, or waits for a yes. What holds it is to be refused
before it can be.
-}
type alias Entry =
    { id : String
    , what : What
    , type_ : Ref
    , contracts : List Ref
    , counts : Bool
    , by : Maybe Ref
    , at : Time.Posix
    , heldBy : List Holder
    }


type alias Holder =
    { what : What, type_ : Ref }


type What
    = Happened Moves
    | Promised Moves
    | Agreed


{-| What an event moved, or what a commitment promises: a contract moves nothing
by itself. A quantity that cannot be computed is missing, and the problems say
why.
-}
type alias Moves =
    { provider : Ref
    , receiver : Ref
    , lot : Maybe Ref
    , unit : Ref
    , quantity : Maybe Float
    , day : String
    }


type alias Gathered =
    { contracts : List Ref
    , items : List Entry
    }


decoder : Decoder Entries
decoder =
    Decode.map4 Entries
        (Decode.field "agent" Sheet.refDecoder)
        (Decode.field "items" (Decode.list entry))
        (Decode.field "left_out" Decode.int)
        (Decode.field "problems" (Decode.list Decode.string))


entry : Decoder Entry
entry =
    Decode.map8 Entry
        (Decode.field "id" Decode.string)
        (Decode.field "kind" Decode.string |> Decode.andThen what)
        (Decode.field "type" Sheet.refDecoder)
        (Decode.field "contracts" (Decode.list Sheet.refDecoder))
        (Decode.field "counts" Decode.bool)
        (Sheet.optional "entered_by" Sheet.refDecoder)
        (Decode.field "entered_at" Iso8601.decoder)
        (Decode.field "held_by"
            (Decode.list
                (Decode.map2 Holder
                    (Decode.field "kind" Decode.string |> Decode.andThen what)
                    (Decode.field "type" Sheet.refDecoder)
                )
            )
        )


what : String -> Decoder What
what kind =
    case kind of
        "event" ->
            Decode.map Happened (Decode.field "moves" movesDecoder)

        "commitment" ->
            Decode.map Promised (Decode.field "moves" movesDecoder)

        "contract" ->
            Decode.succeed Agreed

        _ ->
            Decode.fail ("an item of a kind that has no status: " ++ kind)


movesDecoder : Decoder Moves
movesDecoder =
    Decode.map6 Moves
        (Decode.field "provider" Sheet.refDecoder)
        (Decode.field "receiver" Sheet.refDecoder)
        (Sheet.optional "resource" Sheet.refDecoder)
        (Decode.field "resource_type" Sheet.refDecoder)
        (Sheet.optional "quantity" Decode.float)
        (Decode.field "day" Decode.string)


moves : { a | what : What } -> Maybe Moves
moves one =
    case one.what of
        Happened moved ->
            Just moved

        Promised promised ->
            Just promised

        Agreed ->
            Nothing


{-| The entries of each contract together, the contract last entered in first.
What fulfils two contracts at once is gathered apart from each: it is one
entry, said once.
-}
gathered : List Entry -> List Gathered
gathered entries =
    let
        latest group =
            List.map (.at >> Time.posixToMillis) group.items |> List.maximum |> Maybe.withDefault 0

        -- the contract itself, then what it holds day by day
        order one =
            ( moves one |> Maybe.map .day |> Maybe.withDefault "", one.type_.name )
    in
    List.foldr (\one -> Dict.update (List.map .id one.contracts) (Maybe.withDefault [] >> (::) one >> Just)) Dict.empty entries
        |> Dict.values
        |> List.map (\items -> { contracts = List.head items |> Maybe.map .contracts |> Maybe.withDefault [], items = List.sortBy order items })
        |> List.sortBy (latest >> negate)


{-| The day and the hour of an instant where the page is read.
-}
moment : Time.Zone -> Time.Posix -> { day : String, hour : String }
moment zone at =
    let
        two =
            String.fromInt >> String.padLeft 2 '0'
    in
    { day = String.join "-" [ String.fromInt (Time.toYear zone at), two (month (Time.toMonth zone at)), two (Time.toDay zone at) ]
    , hour = two (Time.toHour zone at) ++ ":" ++ two (Time.toMinute zone at)
    }


month : Time.Month -> Int
month named =
    case named of
        Time.Jan ->
            1

        Time.Feb ->
            2

        Time.Mar ->
            3

        Time.Apr ->
            4

        Time.May ->
            5

        Time.Jun ->
            6

        Time.Jul ->
            7

        Time.Aug ->
            8

        Time.Sep ->
            9

        Time.Oct ->
            10

        Time.Nov ->
            11

        Time.Dec ->
            12
