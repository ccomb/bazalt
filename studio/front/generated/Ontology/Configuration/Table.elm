module Ontology.Configuration.Table exposing
    ( Asked(..)
    , Counted
    , FollowUpRows
    , FollowUpShown
    , MovementRows
    , MovementShown
    , PositionRows
    , PositionShown
    , ProcessColumn(..)
    , ProcessRows
    , ProcessShown
    , Rows(..)
    , ScheduleColumn(..)
    , ScheduleRows
    , ScheduleShown
    , Side(..)
    , Since(..)
    , StatementRows
    , StatementShown
    , StockRows
    , StockShown
    , Table
    , askedDecoder
    , askedEncoder
    , countedDecoder
    , countedEncoder
    , followUpRowsDecoder
    , followUpRowsEncoder
    , followUpShownDecoder
    , followUpShownEncoder
    , movementRowsDecoder
    , movementRowsEncoder
    , movementShownDecoder
    , movementShownEncoder
    , positionRowsDecoder
    , positionRowsEncoder
    , positionShownDecoder
    , positionShownEncoder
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
    , sinceDecoder
    , sinceEncoder
    , statementRowsDecoder
    , statementRowsEncoder
    , statementShownDecoder
    , statementShownEncoder
    , stockRowsDecoder
    , stockRowsEncoder
    , stockShownDecoder
    , stockShownEncoder
    , tableDecoder
    , tableEncoder
    )

import Json.Decode
import Json.Decode.Pipeline
import Json.Encode
import Maybe.Extra
import Ontology.Configuration.Table.FollowUpColumn
import Ontology.Configuration.Table.MovementColumn
import Ontology.Configuration.Table.PositionColumn
import Ontology.Configuration.Table.StatementColumn
import Ontology.Configuration.Table.StockColumn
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
    | FromFollowUps { followUps : FollowUpRows }
    | FromStatement { statement : StatementRows }
    | FromStock { stock : StockRows }
    | FromPosition { position : PositionRows }
    | FromMovements { movements : MovementRows }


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

        FromFollowUps b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "FromFollowUps" )
                , ( "followUps", followUpRowsEncoder b.followUps )
                ]

        FromStatement b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "FromStatement" )
                , ( "statement", statementRowsEncoder b.statement )
                ]

        FromStock b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "FromStock" )
                , ( "stock", stockRowsEncoder b.stock )
                ]

        FromPosition b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "FromPosition" )
                , ( "position", positionRowsEncoder b.position )
                ]

        FromMovements b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "FromMovements" )
                , ( "movements", movementRowsEncoder b.movements )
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

                    "FromFollowUps" ->
                        Json.Decode.map FromFollowUps
                            (Json.Decode.succeed (\b -> { followUps = b })
                                |> Json.Decode.Pipeline.required "followUps" followUpRowsDecoder
                            )

                    "FromStatement" ->
                        Json.Decode.map FromStatement
                            (Json.Decode.succeed (\b -> { statement = b })
                                |> Json.Decode.Pipeline.required "statement" statementRowsDecoder
                            )

                    "FromStock" ->
                        Json.Decode.map FromStock
                            (Json.Decode.succeed (\b -> { stock = b })
                                |> Json.Decode.Pipeline.required "stock" stockRowsDecoder
                            )

                    "FromPosition" ->
                        Json.Decode.map FromPosition
                            (Json.Decode.succeed (\b -> { position = b })
                                |> Json.Decode.Pipeline.required "position" positionRowsDecoder
                            )

                    "FromMovements" ->
                        Json.Decode.map FromMovements
                            (Json.Decode.succeed (\b -> { movements = b })
                                |> Json.Decode.Pipeline.required "movements" movementRowsDecoder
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


type Since
    = StartOfMonth
    | StartOfYear


sinceEncoder : Since -> Json.Encode.Value
sinceEncoder a =
    case a of
        StartOfMonth ->
            Json.Encode.string "StartOfMonth"

        StartOfYear ->
            Json.Encode.string "StartOfYear"


sinceDecoder : Json.Decode.Decoder Since
sinceDecoder =
    Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "StartOfMonth" ->
                        Json.Decode.succeed StartOfMonth

                    "StartOfYear" ->
                        Json.Decode.succeed StartOfYear

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )


type alias ScheduleRows =
    { side : Maybe Side
    , partnerWithin : Maybe Prng.Uuid.Uuid
    , resourceTypeWithin : Maybe Prng.Uuid.Uuid
    , shown : List ScheduleShown
    , gatheredBy : Maybe ScheduleColumn
    , opens : Maybe Prng.Uuid.Uuid
    }


scheduleRowsEncoder : ScheduleRows -> Json.Encode.Value
scheduleRowsEncoder a =
    Json.Encode.object
        [ ( "side", Maybe.Extra.unwrap Json.Encode.null sideEncoder a.side )
        , ( "partnerWithin", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.partnerWithin )
        , ( "resourceTypeWithin", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.resourceTypeWithin )
        , ( "shown", Json.Encode.list scheduleShownEncoder a.shown )
        , ( "gatheredBy", Maybe.Extra.unwrap Json.Encode.null scheduleColumnEncoder a.gatheredBy )
        , ( "opens", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.opens )
        ]


scheduleRowsDecoder : Json.Decode.Decoder ScheduleRows
scheduleRowsDecoder =
    Json.Decode.succeed ScheduleRows
        |> Json.Decode.Pipeline.required "side" (Json.Decode.nullable sideDecoder)
        |> Json.Decode.Pipeline.required "partnerWithin" (Json.Decode.nullable Prng.Uuid.decoder)
        |> Json.Decode.Pipeline.required "resourceTypeWithin" (Json.Decode.nullable Prng.Uuid.decoder)
        |> Json.Decode.Pipeline.required "shown" (Json.Decode.list scheduleShownDecoder)
        |> Json.Decode.Pipeline.required "gatheredBy" (Json.Decode.nullable scheduleColumnDecoder)
        |> Json.Decode.Pipeline.required "opens" (Json.Decode.nullable Prng.Uuid.decoder)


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


type alias FollowUpRows =
    { contract : Asked
    , side : Maybe Side
    , shown : List FollowUpShown
    , gatheredBy : Maybe Ontology.Configuration.Table.FollowUpColumn.FollowUpColumn
    , opens : Maybe Prng.Uuid.Uuid
    , proposedToo : Bool
    }


followUpRowsEncoder : FollowUpRows -> Json.Encode.Value
followUpRowsEncoder a =
    Json.Encode.object
        [ ( "contract", askedEncoder a.contract )
        , ( "side", Maybe.Extra.unwrap Json.Encode.null sideEncoder a.side )
        , ( "shown", Json.Encode.list followUpShownEncoder a.shown )
        , ( "gatheredBy", Maybe.Extra.unwrap Json.Encode.null Ontology.Configuration.Table.FollowUpColumn.followUpColumnEncoder a.gatheredBy )
        , ( "opens", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.opens )
        , ( "proposedToo", Json.Encode.bool a.proposedToo )
        ]


followUpRowsDecoder : Json.Decode.Decoder FollowUpRows
followUpRowsDecoder =
    Json.Decode.succeed FollowUpRows
        |> Json.Decode.Pipeline.required "contract" askedDecoder
        |> Json.Decode.Pipeline.required "side" (Json.Decode.nullable sideDecoder)
        |> Json.Decode.Pipeline.required "shown" (Json.Decode.list followUpShownDecoder)
        |> Json.Decode.Pipeline.required "gatheredBy" (Json.Decode.nullable Ontology.Configuration.Table.FollowUpColumn.followUpColumnDecoder)
        |> Json.Decode.Pipeline.required "opens" (Json.Decode.nullable Prng.Uuid.decoder)
        |> Json.Decode.Pipeline.required "proposedToo" Json.Decode.bool


type alias StatementRows =
    { side : Maybe Side
    , partnerWithin : Maybe Prng.Uuid.Uuid
    , resourceTypeWithin : Maybe Prng.Uuid.Uuid
    , openOnly : Bool
    , shown : List StatementShown
    , gatheredBy : Maybe Ontology.Configuration.Table.StatementColumn.StatementColumn
    }


statementRowsEncoder : StatementRows -> Json.Encode.Value
statementRowsEncoder a =
    Json.Encode.object
        [ ( "side", Maybe.Extra.unwrap Json.Encode.null sideEncoder a.side )
        , ( "partnerWithin", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.partnerWithin )
        , ( "resourceTypeWithin", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.resourceTypeWithin )
        , ( "openOnly", Json.Encode.bool a.openOnly )
        , ( "shown", Json.Encode.list statementShownEncoder a.shown )
        , ( "gatheredBy", Maybe.Extra.unwrap Json.Encode.null Ontology.Configuration.Table.StatementColumn.statementColumnEncoder a.gatheredBy )
        ]


statementRowsDecoder : Json.Decode.Decoder StatementRows
statementRowsDecoder =
    Json.Decode.succeed StatementRows
        |> Json.Decode.Pipeline.required "side" (Json.Decode.nullable sideDecoder)
        |> Json.Decode.Pipeline.required "partnerWithin" (Json.Decode.nullable Prng.Uuid.decoder)
        |> Json.Decode.Pipeline.required "resourceTypeWithin" (Json.Decode.nullable Prng.Uuid.decoder)
        |> Json.Decode.Pipeline.required "openOnly" Json.Decode.bool
        |> Json.Decode.Pipeline.required "shown" (Json.Decode.list statementShownDecoder)
        |> Json.Decode.Pipeline.required "gatheredBy" (Json.Decode.nullable Ontology.Configuration.Table.StatementColumn.statementColumnDecoder)


type alias StockRows =
    { resourceTypeWithin : Maybe Prng.Uuid.Uuid
    , countedIn : Maybe Counted
    , shown : List StockShown
    , gatheredBy : Maybe Ontology.Configuration.Table.StockColumn.StockColumn
    }


stockRowsEncoder : StockRows -> Json.Encode.Value
stockRowsEncoder a =
    Json.Encode.object
        [ ( "resourceTypeWithin", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.resourceTypeWithin )
        , ( "countedIn", Maybe.Extra.unwrap Json.Encode.null countedEncoder a.countedIn )
        , ( "shown", Json.Encode.list stockShownEncoder a.shown )
        , ( "gatheredBy", Maybe.Extra.unwrap Json.Encode.null Ontology.Configuration.Table.StockColumn.stockColumnEncoder a.gatheredBy )
        ]


stockRowsDecoder : Json.Decode.Decoder StockRows
stockRowsDecoder =
    Json.Decode.succeed StockRows
        |> Json.Decode.Pipeline.required "resourceTypeWithin" (Json.Decode.nullable Prng.Uuid.decoder)
        |> Json.Decode.Pipeline.required "countedIn" (Json.Decode.nullable countedDecoder)
        |> Json.Decode.Pipeline.required "shown" (Json.Decode.list stockShownDecoder)
        |> Json.Decode.Pipeline.required "gatheredBy" (Json.Decode.nullable Ontology.Configuration.Table.StockColumn.stockColumnDecoder)


type alias PositionRows =
    { towards : Prng.Uuid.Uuid
    , shown : List PositionShown
    , gatheredBy : Maybe Ontology.Configuration.Table.PositionColumn.PositionColumn
    }


positionRowsEncoder : PositionRows -> Json.Encode.Value
positionRowsEncoder a =
    Json.Encode.object
        [ ( "towards", Prng.Uuid.encode a.towards )
        , ( "shown", Json.Encode.list positionShownEncoder a.shown )
        , ( "gatheredBy", Maybe.Extra.unwrap Json.Encode.null Ontology.Configuration.Table.PositionColumn.positionColumnEncoder a.gatheredBy )
        ]


positionRowsDecoder : Json.Decode.Decoder PositionRows
positionRowsDecoder =
    Json.Decode.succeed PositionRows
        |> Json.Decode.Pipeline.required "towards" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "shown" (Json.Decode.list positionShownDecoder)
        |> Json.Decode.Pipeline.required "gatheredBy" (Json.Decode.nullable Ontology.Configuration.Table.PositionColumn.positionColumnDecoder)


type alias MovementRows =
    { since : Since
    , resourceTypeWithin : Maybe Prng.Uuid.Uuid
    , shown : List MovementShown
    }


movementRowsEncoder : MovementRows -> Json.Encode.Value
movementRowsEncoder a =
    Json.Encode.object
        [ ( "since", sinceEncoder a.since )
        , ( "resourceTypeWithin", Maybe.Extra.unwrap Json.Encode.null Prng.Uuid.encode a.resourceTypeWithin )
        , ( "shown", Json.Encode.list movementShownEncoder a.shown )
        ]


movementRowsDecoder : Json.Decode.Decoder MovementRows
movementRowsDecoder =
    Json.Decode.succeed MovementRows
        |> Json.Decode.Pipeline.required "since" sinceDecoder
        |> Json.Decode.Pipeline.required "resourceTypeWithin" (Json.Decode.nullable Prng.Uuid.decoder)
        |> Json.Decode.Pipeline.required "shown" (Json.Decode.list movementShownDecoder)


type alias FollowUpShown =
    { column : Ontology.Configuration.Table.FollowUpColumn.FollowUpColumn
    , heading : String
    }


followUpShownEncoder : FollowUpShown -> Json.Encode.Value
followUpShownEncoder a =
    Json.Encode.object
        [ ( "column", Ontology.Configuration.Table.FollowUpColumn.followUpColumnEncoder a.column )
        , ( "heading", Json.Encode.string a.heading )
        ]


followUpShownDecoder : Json.Decode.Decoder FollowUpShown
followUpShownDecoder =
    Json.Decode.succeed FollowUpShown
        |> Json.Decode.Pipeline.required "column" Ontology.Configuration.Table.FollowUpColumn.followUpColumnDecoder
        |> Json.Decode.Pipeline.required "heading" Json.Decode.string


type alias StatementShown =
    { column : Ontology.Configuration.Table.StatementColumn.StatementColumn
    , heading : String
    }


statementShownEncoder : StatementShown -> Json.Encode.Value
statementShownEncoder a =
    Json.Encode.object
        [ ( "column", Ontology.Configuration.Table.StatementColumn.statementColumnEncoder a.column )
        , ( "heading", Json.Encode.string a.heading )
        ]


statementShownDecoder : Json.Decode.Decoder StatementShown
statementShownDecoder =
    Json.Decode.succeed StatementShown
        |> Json.Decode.Pipeline.required "column" Ontology.Configuration.Table.StatementColumn.statementColumnDecoder
        |> Json.Decode.Pipeline.required "heading" Json.Decode.string


type alias StockShown =
    { column : Ontology.Configuration.Table.StockColumn.StockColumn
    , heading : String
    }


stockShownEncoder : StockShown -> Json.Encode.Value
stockShownEncoder a =
    Json.Encode.object
        [ ( "column", Ontology.Configuration.Table.StockColumn.stockColumnEncoder a.column )
        , ( "heading", Json.Encode.string a.heading )
        ]


stockShownDecoder : Json.Decode.Decoder StockShown
stockShownDecoder =
    Json.Decode.succeed StockShown
        |> Json.Decode.Pipeline.required "column" Ontology.Configuration.Table.StockColumn.stockColumnDecoder
        |> Json.Decode.Pipeline.required "heading" Json.Decode.string


type alias PositionShown =
    { column : Ontology.Configuration.Table.PositionColumn.PositionColumn
    , heading : String
    }


positionShownEncoder : PositionShown -> Json.Encode.Value
positionShownEncoder a =
    Json.Encode.object
        [ ( "column", Ontology.Configuration.Table.PositionColumn.positionColumnEncoder a.column )
        , ( "heading", Json.Encode.string a.heading )
        ]


positionShownDecoder : Json.Decode.Decoder PositionShown
positionShownDecoder =
    Json.Decode.succeed PositionShown
        |> Json.Decode.Pipeline.required "column" Ontology.Configuration.Table.PositionColumn.positionColumnDecoder
        |> Json.Decode.Pipeline.required "heading" Json.Decode.string


type alias MovementShown =
    { column : Ontology.Configuration.Table.MovementColumn.MovementColumn
    , heading : String
    }


movementShownEncoder : MovementShown -> Json.Encode.Value
movementShownEncoder a =
    Json.Encode.object
        [ ( "column", Ontology.Configuration.Table.MovementColumn.movementColumnEncoder a.column )
        , ( "heading", Json.Encode.string a.heading )
        ]


movementShownDecoder : Json.Decode.Decoder MovementShown
movementShownDecoder =
    Json.Decode.succeed MovementShown
        |> Json.Decode.Pipeline.required "column" Ontology.Configuration.Table.MovementColumn.movementColumnDecoder
        |> Json.Decode.Pipeline.required "heading" Json.Decode.string


type alias Counted =
    { unit : Prng.Uuid.Uuid, roundUp : Bool }


countedEncoder : Counted -> Json.Encode.Value
countedEncoder a =
    Json.Encode.object
        [ ( "unit", Prng.Uuid.encode a.unit )
        , ( "roundUp", Json.Encode.bool a.roundUp )
        ]


countedDecoder : Json.Decode.Decoder Counted
countedDecoder =
    Json.Decode.succeed Counted
        |> Json.Decode.Pipeline.required "unit" Prng.Uuid.decoder
        |> Json.Decode.Pipeline.required "roundUp" Json.Decode.bool


type Asked
    = Every
    | Fixed { value : Prng.Uuid.Uuid }
    | AtReading


askedEncoder : Asked -> Json.Encode.Value
askedEncoder a =
    case a of
        Every ->
            Json.Encode.object [ ( "type", Json.Encode.string "Every" ) ]

        Fixed b ->
            Json.Encode.object
                [ ( "type", Json.Encode.string "Fixed" )
                , ( "value", Prng.Uuid.encode b.value )
                ]

        AtReading ->
            Json.Encode.object [ ( "type", Json.Encode.string "AtReading" ) ]


askedDecoder : Json.Decode.Decoder Asked
askedDecoder =
    Json.Decode.field "type" Json.Decode.string
        |> Json.Decode.andThen
            (\a ->
                case a of
                    "Every" ->
                        Json.Decode.succeed Every

                    "Fixed" ->
                        Json.Decode.map Fixed
                            (Json.Decode.succeed (\b -> { value = b })
                                |> Json.Decode.Pipeline.required "value" Prng.Uuid.decoder
                            )

                    "AtReading" ->
                        Json.Decode.succeed AtReading

                    _ ->
                        Json.Decode.fail "No matching constructor"
            )
