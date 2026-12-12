module Ontology.Configuration.Table exposing
    ( ProcessColumn(..)
    , ProcessRows
    , ProcessShown
    , Rows(..)
    , ScheduleColumn(..)
    , ScheduleRows
    , ScheduleShown
    , Side(..)
    , Table
    , processColumnDecoder
    , processColumnEncoder
    , processRowsDecoder
    , processRowsEncoder
    , processShownDecoder
    , processShownEncoder
    , rowsDecoder
    , rowsEncoder
    , scheduleColumnDecoder
    , scheduleColumnEncoder
    , scheduleRowsDecoder
    , scheduleRowsEncoder
    , scheduleShownDecoder
    , scheduleShownEncoder
    , sideDecoder
    , sideEncoder
    , tableDecoder
    , tableEncoder
    )

import Json.Decode
import Json.Decode.Pipeline
import Json.Encode
import Maybe.Extra
import Prng.Uuid


type alias Table =
    { uuid : Prng.Uuid.Uuid, name : String, rows : Rows }


tableEncoder : Table -> Json.Encode.Value
tableEncoder a =
    Json.Encode.object
        [ ( "uuid", Prng.Uuid.encode a.uuid )
        , ( "name", Json.Encode.string a.name )
        , ( "rows", rowsEncoder a.rows )
        ]


tableDecoder : Json.Decode.Decoder Table
tableDecoder =
    Json.Decode.succeed Table
        |> Json.Decode.Pipeline.required "uuid" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "name" Json.Decode.string
        |> Json.Decode.Pipeline.required "rows" rowsDecoder


type Rows
    = FromSchedule { schedule : ScheduleRows }
    | FromProcesses { processes : ProcessRows }


rowsEncoder : Rows -> Json.Encode.Value
rowsEncoder a =
    case a of
        FromSchedule b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "FromSchedule" )
                , ( "schedule", scheduleRowsEncoder b.schedule )
                ]

        FromProcesses b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "FromProcesses" )
                , ( "processes", processRowsEncoder b.processes )
                ]


rowsDecoder : Json.Decode.Decoder Rows
rowsDecoder =
    Json.Decode.field "type" Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "FromSchedule" ->
                        Json.Decode.map FromSchedule
                            (Json.Decode.succeed (\b -> { schedule = b })
                                |> Json.Decode.Pipeline.required "schedule" scheduleRowsDecoder
                            )

                    "FromProcesses" ->
                        Json.Decode.map FromProcesses
                            (Json.Decode.succeed (\b -> { processes = b })
                                |> Json.Decode.Pipeline.required "processes" processRowsDecoder
                            )

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )


type Side
    = Provides
    | Receives


sideEncoder : Side -> Json.Encode.Value
sideEncoder a =
    case a of
        Provides ->
            Json.Encode.string "Provides"

        Receives ->
            Json.Encode.string "Receives"


sideDecoder : Json.Decode.Decoder Side
sideDecoder =
    Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "Provides" ->
                        Json.Decode.succeed Provides

                    "Receives" ->
                        Json.Decode.succeed Receives

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )


type alias ScheduleRows =
    { side : Maybe Side
    , partnerWithin : Maybe Prng.Uuid.Uuid
    , resourceTypeWithin : Maybe Prng.Uuid.Uuid
    , shown : List ScheduleShown
    , gatheredBy : Maybe ScheduleColumn
    }


scheduleRowsEncoder : ScheduleRows -> Json.Encode.Value
scheduleRowsEncoder a =
    Json.Encode.object
        [ ( "side", Maybe.Extra.unwrap Json.Encode.null sideEncoder a.side )
        , ( "partnerWithin", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.partnerWithin )
        , ( "resourceTypeWithin", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.resourceTypeWithin )
        , ( "shown", Json.Encode.list scheduleShownEncoder a.shown )
        , ( "gatheredBy", Maybe.Extra.unwrap Json.Encode.null scheduleColumnEncoder a.gatheredBy )
        ]


scheduleRowsDecoder : Json.Decode.Decoder ScheduleRows
scheduleRowsDecoder =
    Json.Decode.succeed ScheduleRows
        |> Json.Decode.Pipeline.required "side" (Json.Decode.nullable sideDecoder)
        |> Json.Decode.Pipeline.required "partnerWithin" (Json.Decode.nullable Prng.Uuid.decoder)
        |> Json.Decode.Pipeline.required "resourceTypeWithin" (Json.Decode.nullable Prng.Uuid.decoder)
        |> Json.Decode.Pipeline.required "shown" (Json.Decode.list scheduleShownDecoder)
        |> Json.Decode.Pipeline.required "gatheredBy" (Json.Decode.nullable scheduleColumnDecoder)


type alias ScheduleShown =
    { column : ScheduleColumn, heading : String }


scheduleShownEncoder : ScheduleShown -> Json.Encode.Value
scheduleShownEncoder a =
    Json.Encode.object
        [ ( "column", scheduleColumnEncoder a.column )
        , ( "heading", Json.Encode.string a.heading )
        ]


scheduleShownDecoder : Json.Decode.Decoder ScheduleShown
scheduleShownDecoder =
    Json.Decode.succeed ScheduleShown
        |> Json.Decode.Pipeline.required "column" scheduleColumnDecoder
        |> Json.Decode.Pipeline.required "heading" Json.Decode.string


type ScheduleColumn
    = Due
    | Provider
    | Receiver
    | Partner
    | ResourceType
    | Amount
    | Settled
    | Remaining
    | Contract


scheduleColumnEncoder : ScheduleColumn -> Json.Encode.Value
scheduleColumnEncoder a =
    case a of
        Due ->
            Json.Encode.string "Due"

        Provider ->
            Json.Encode.string "Provider"

        Receiver ->
            Json.Encode.string "Receiver"

        Partner ->
            Json.Encode.string "Partner"

        ResourceType ->
            Json.Encode.string "ResourceType"

        Amount ->
            Json.Encode.string "Amount"

        Settled ->
            Json.Encode.string "Settled"

        Remaining ->
            Json.Encode.string "Remaining"

        Contract ->
            Json.Encode.string "Contract"


scheduleColumnDecoder : Json.Decode.Decoder ScheduleColumn
scheduleColumnDecoder =
    Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "Due" ->
                        Json.Decode.succeed Due

                    "Provider" ->
                        Json.Decode.succeed Provider

                    "Receiver" ->
                        Json.Decode.succeed Receiver

                    "Partner" ->
                        Json.Decode.succeed Partner

                    "ResourceType" ->
                        Json.Decode.succeed ResourceType

                    "Amount" ->
                        Json.Decode.succeed Amount

                    "Settled" ->
                        Json.Decode.succeed Settled

                    "Remaining" ->
                        Json.Decode.succeed Remaining

                    "Contract" ->
                        Json.Decode.succeed Contract

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )


type alias ProcessRows =
    { valuedIn : Prng.Uuid.Uuid
    , under : Maybe Prng.Uuid.Uuid
    , shown : List ProcessShown
    , gatheredBy : Maybe ProcessColumn
    }


processRowsEncoder : ProcessRows -> Json.Encode.Value
processRowsEncoder a =
    Json.Encode.object
        [ ( "valuedIn", Prng.Uuid.encode a.valuedIn )
        , ( "under", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.under )
        , ( "shown", Json.Encode.list processShownEncoder a.shown )
        , ( "gatheredBy", Maybe.Extra.unwrap Json.Encode.null processColumnEncoder a.gatheredBy )
        ]


processRowsDecoder : Json.Decode.Decoder ProcessRows
processRowsDecoder =
    Json.Decode.succeed ProcessRows
        |> Json.Decode.Pipeline.required "valuedIn" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "under" (Json.Decode.nullable Prng.Uuid.decoder)
        |> Json.Decode.Pipeline.required "shown" (Json.Decode.list processShownDecoder)
        |> Json.Decode.Pipeline.required "gatheredBy" (Json.Decode.nullable processColumnDecoder)


type alias ProcessShown =
    { column : ProcessColumn, heading : String }


processShownEncoder : ProcessShown -> Json.Encode.Value
processShownEncoder a =
    Json.Encode.object
        [ ( "column", processColumnEncoder a.column )
        , ( "heading", Json.Encode.string a.heading )
        ]


processShownDecoder : Json.Decode.Decoder ProcessShown
processShownDecoder =
    Json.Decode.succeed ProcessShown
        |> Json.Decode.Pipeline.required "column" processColumnDecoder
        |> Json.Decode.Pipeline.required "heading" Json.Decode.string


type ProcessColumn
    = Process
    | Cost
    | Revenue
    | SoldItem
    | Bought
    | UnitCost
    | SoldQuantity
    | CostOfSold
    | Margin


processColumnEncoder : ProcessColumn -> Json.Encode.Value
processColumnEncoder a =
    case a of
        Process ->
            Json.Encode.string "Process"

        Cost ->
            Json.Encode.string "Cost"

        Revenue ->
            Json.Encode.string "Revenue"

        SoldItem ->
            Json.Encode.string "SoldItem"

        Bought ->
            Json.Encode.string "Bought"

        UnitCost ->
            Json.Encode.string "UnitCost"

        SoldQuantity ->
            Json.Encode.string "SoldQuantity"

        CostOfSold ->
            Json.Encode.string "CostOfSold"

        Margin ->
            Json.Encode.string "Margin"


processColumnDecoder : Json.Decode.Decoder ProcessColumn
processColumnDecoder =
    Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "Process" ->
                        Json.Decode.succeed Process

                    "Cost" ->
                        Json.Decode.succeed Cost

                    "Revenue" ->
                        Json.Decode.succeed Revenue

                    "SoldItem" ->
                        Json.Decode.succeed SoldItem

                    "Bought" ->
                        Json.Decode.succeed Bought

                    "UnitCost" ->
                        Json.Decode.succeed UnitCost

                    "SoldQuantity" ->
                        Json.Decode.succeed SoldQuantity

                    "CostOfSold" ->
                        Json.Decode.succeed CostOfSold

                    "Margin" ->
                        Json.Decode.succeed Margin

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )
