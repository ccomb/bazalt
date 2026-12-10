module ContractType.TermForm exposing (Model, Msg, edit, init, sentence, toTerm, update, view)

{-| A term of a contract type, as the studio shows it and enters it: what
fires it, what it does and the days between which it holds. The fields and the
words are those of the gateway's operations that add a term.
-}

import Configuration.Zone.View exposing (displayZone)
import Day exposing (DayInput)
import Dict
import Element exposing (Element, column, el, none, paddingXY, row, spacing, text, wrappedRow)
import Element.Font as Font
import Expression.Rational as Rational
import Expression.RationalInput as RationalInput exposing (RationalInput)
import Ontology.Configuration.Zone exposing (Zone(..))
import Ontology.ContractType.Term exposing (Amount, Base(..), Creation, DueStep(..), Effect(..), Party(..), Share, Term, Trigger(..))
import Ontology.Hierarchy.Type as HType
import Ontology.Prim exposing (Rational)
import Ontology.Scope exposing (Scope(..))
import Ontology.Type as OType exposing (Type)
import Ontology.Typed.Type as TType
import Prng.Uuid exposing (Uuid)
import State exposing (State)
import Time exposing (millisToPosix, posixToMillis)
import Type
import View exposing (button, h3, p)
import View.FlatSelect exposing (flatSelect)
import View.Radio as Radio
import View.Style exposing (size)


type Kind
    = PriceAddition
    | DueDate
    | NewCommitment


type Moment
    = Committed
    | Fulfilled


type Side
    = TheProvider
    | TheReceiver
    | AnAgent


type alias Model =
    { -- the term being corrected: it keeps its identifier, and what it created keeps its own
      editing : Maybe Uuid
    , kind : Kind
    , moment : Moment
    , firedBy : Maybe Uuid
    , ratio : RationalInput
    , roundTo : RationalInput
    , base : Base
    , due : List DueStep
    , days : String
    , dayOfMonth : String
    , commitmentType : Maybe Uuid
    , provider : Side
    , providerAgent : Maybe Uuid
    , receiver : Side
    , receiverAgent : Maybe Uuid
    , expressedIn : Maybe Uuid
    , notFor : Maybe Uuid
    , since : DayInput
    , ended : DayInput
    }


type Msg
    = InputKind Kind
    | InputMoment Moment
    | InputFiredBy (Maybe Uuid)
    | InputRatio RationalInput
    | InputRoundTo RationalInput
    | InputBase Base
    | InputDays String
    | InputDayOfMonth String
    | AddStep DueStep
    | ClearSteps
    | InputCommitmentType (Maybe Uuid)
    | InputProvider Side
    | InputProviderAgent (Maybe Uuid)
    | InputReceiver Side
    | InputReceiverAgent (Maybe Uuid)
    | InputExpressedIn (Maybe Uuid)
    | InputNotFor (Maybe Uuid)
    | InputSince DayInput
    | InputEnded DayInput


init : Model
init =
    { editing = Nothing
    , kind = PriceAddition
    , moment = Fulfilled
    , firedBy = Nothing
    , ratio = ""
    , roundTo = "0.01"
    , base = WithAdditions
    , due = []
    , days = ""
    , dayOfMonth = ""
    , commitmentType = Nothing
    , provider = TheProvider
    , providerAgent = Nothing
    , receiver = TheReceiver
    , receiverAgent = Nothing
    , expressedIn = Nothing
    , notFor = Nothing
    , since = ""
    , ended = ""
    }


update : Msg -> Model -> Model
update msg m =
    case msg of
        InputKind kind ->
            { m | kind = kind }

        InputMoment moment ->
            { m | moment = moment, firedBy = Nothing }

        InputFiredBy uuid ->
            { m | firedBy = uuid }

        InputRatio ratio ->
            { m | ratio = ratio }

        InputRoundTo roundTo ->
            { m | roundTo = roundTo }

        InputBase base ->
            { m | base = base }

        InputDays days ->
            { m | days = days }

        InputDayOfMonth day ->
            { m | dayOfMonth = day }

        AddStep step ->
            { m | due = m.due ++ [ step ], days = "", dayOfMonth = "" }

        ClearSteps ->
            { m | due = [] }

        InputCommitmentType uuid ->
            { m | commitmentType = uuid }

        InputProvider side ->
            { m | provider = side, providerAgent = Nothing }

        InputProviderAgent uuid ->
            { m | providerAgent = uuid }

        InputReceiver side ->
            { m | receiver = side, receiverAgent = Nothing }

        InputReceiverAgent uuid ->
            { m | receiverAgent = uuid }

        InputExpressedIn uuid ->
            { m | expressedIn = uuid }

        InputNotFor uuid ->
            { m | notFor = uuid }

        InputSince since ->
            { m | since = since }

        InputEnded ended ->
            { m | ended = ended }


aDay : Int
aDay =
    86400000


{-| The user type a scope asks for among the items of a kind, when it asks
for nothing else: the only scope the form writes. A scope that names another
kind is not one of them: the engine reads it as it is written, and it may
match nothing.
-}
userType : Type -> Scope -> Maybe Uuid
userType kind scope =
    case scope of
        HasUserType t uuid ->
            if t == kind then
                Just uuid

            else
                Nothing

        Empty ->
            Nothing

        Anything ->
            Nothing

        IsItem _ _ ->
            Nothing

        HasType _ ->
            Nothing

        And _ _ ->
            Nothing

        Or _ _ ->
            Nothing

        Not _ ->
            Nothing

        Identified _ ->
            Nothing


{-| The agent type a created commitment is not for, when the scope of its
agents is one the form writes: every agent, or all but those of one type.
-}
allBut : Scope -> Maybe (Maybe Uuid)
allBut scope =
    case scope of
        Anything ->
            Just Nothing

        Not inner ->
            userType (OType.TType TType.Agent) inner |> Maybe.map Just

        Empty ->
            Nothing

        IsItem _ _ ->
            Nothing

        HasUserType _ _ ->
            Nothing

        HasType _ ->
            Nothing

        And _ _ ->
            Nothing

        Or _ _ ->
            Nothing

        Identified _ ->
            Nothing


{-| The form filled with a term, to say it again as it should be, or nothing
when the term says more than the form can hold (a scope written through the
gateway): saving it from the form would change what it says.
-}
edit : Term -> Maybe Model
edit term =
    let
        ( moment, fires ) =
            case term.trigger of
                WhenCommitted scope ->
                    ( Committed, userType (OType.TType TType.Commitment) scope )

                WhenFulfilled scope ->
                    ( Fulfilled, userType (OType.TType TType.Event) scope )

        side party =
            case party of
                TriggerProvider ->
                    ( TheProvider, Nothing )

                TriggerReceiver ->
                    ( TheReceiver, Nothing )

                Named uuid ->
                    ( AnAgent, Just uuid )

        held firedBy =
            { init
                | editing = Just term.uuid
                , moment = moment
                , firedBy = Just firedBy
                , since =
                    if posixToMillis term.since == 0 then
                        ""

                    else
                        Day.toIso term.since

                -- the journal holds the first instant the term no longer holds: the last day is the day before
                , ended = term.ended |> Maybe.map (\ended -> Day.toIso (millisToPosix (posixToMillis ended - aDay))) |> Maybe.withDefault ""
            }

        shared share form =
            { form | ratio = percent share.ratio, roundTo = Rational.display share.roundTo }

        filled form =
            case term.effect of
                AddsToPrice share ->
                    Just (shared share { form | kind = PriceAddition })

                Schedules amount ->
                    Just (shared amount.share { form | kind = DueDate, base = amount.base, due = amount.due })

                Creates creation ->
                    allBut creation.among |> Maybe.map (created form creation)

        created form creation notFor =
            let
                ( provider, providerAgent ) =
                    side creation.provider

                ( receiver, receiverAgent ) =
                    side creation.receiver
            in
            shared creation.amount.share
                { form
                    | kind = NewCommitment
                    , base = creation.amount.base
                    , due = creation.amount.due
                    , commitmentType = Just creation.type_
                    , provider = provider
                    , providerAgent = providerAgent
                    , receiver = receiver
                    , receiverAgent = receiverAgent
                    , expressedIn = creation.expressedIn
                    , notFor = notFor
                }
    in
    fires |> Maybe.andThen (held >> filled)


{-| The term the form says, under the identifier given when it is a new one,
or what is still missing.
-}
toTerm : Uuid -> Model -> Result String Term
toTerm fresh m =
    let
        trigger =
            m.firedBy
                |> Result.fromMaybe "Choose the type that fires the term"
                |> Result.map
                    (\uuid ->
                        case m.moment of
                            Committed ->
                                WhenCommitted (HasUserType (OType.TType TType.Commitment) uuid)

                            Fulfilled ->
                                WhenFulfilled (HasUserType (OType.TType TType.Event) uuid)
                    )

        share =
            Result.map2 Share
                (Rational.fromString m.ratio |> Result.mapError (always "Give the share, 20% or 0.2"))
                (Rational.fromString m.roundTo
                    |> Result.mapError (always "Give the rounding step, 0.01 for a cent")
                    |> Result.andThen
                        (\step ->
                            if step.numerator * step.denominator > 0 then
                                Ok step

                            else
                                Err "The rounding step is above zero"
                        )
                )

        amount =
            Result.map (\s -> Amount s m.base m.due) share

        party side agent =
            case side of
                TheProvider ->
                    Ok TriggerProvider

                TheReceiver ->
                    Ok TriggerReceiver

                AnAgent ->
                    agent |> Maybe.map Named |> Result.fromMaybe "Choose the agent"

        effect =
            case m.kind of
                PriceAddition ->
                    Result.map AddsToPrice share

                DueDate ->
                    Result.map Schedules amount

                NewCommitment ->
                    Result.map4
                        (\type_ provider receiver a ->
                            Creates
                                (Creation type_
                                    provider
                                    receiver
                                    a
                                    m.expressedIn
                                    (m.notFor |> Maybe.map (HasUserType (OType.TType TType.Agent) >> Not) |> Maybe.withDefault Anything)
                                )
                        )
                        (m.commitmentType |> Result.fromMaybe "Choose the type of the commitment created")
                        (party m.provider m.providerAgent)
                        (party m.receiver m.receiverAgent)
                        amount

        since =
            if m.since == "" then
                Ok (millisToPosix 0)

            else
                Day.fromIso m.since

        ended =
            if m.ended == "" then
                Ok Nothing

            else
                Day.fromIso m.ended |> Result.map (\day -> Just (millisToPosix (posixToMillis day + aDay)))

        -- the engine refuses a term that ends before it starts, and one that holds on no day says nothing
        held from to =
            case to of
                Just end ->
                    if posixToMillis end > posixToMillis from then
                        Ok ( from, to )

                    else
                        Err "The last day is not before the first one"

                Nothing ->
                    Ok ( from, to )
    in
    Result.map3 (\t ( from, to ) e -> Term (Maybe.withDefault fresh m.editing) t from to e)
        trigger
        (Result.map2 held since ended |> Result.andThen identity)
        effect


percent : Rational -> String
percent r =
    let
        hundredths =
            Rational.display { r | numerator = r.numerator * 100 }
    in
    -- a third is not a decimal number of percents: it stays the fraction that was typed, which the form reads again
    if String.contains "/" hundredths then
        Rational.display r

    else
        hundredths ++ "%"


stepSaid : DueStep -> String
stepSaid s =
    case s of
        AddDays n ->
            String.fromInt n ++ " days later"

        EndOfMonth ->
            "at the end of the month"

        NextDayOfMonth n ->
            "on the next day " ++ String.fromInt n ++ " of a month"


dueOn : List DueStep -> String
dueOn steps =
    if List.isEmpty steps then
        "due the same day"

    else
        "due " ++ String.join ", then " (List.map stepSaid steps)


{-| A term said in one sentence.
-}
sentence : State -> Term -> String
sentence s term =
    let
        name t =
            displayZone s SmallcardZone t

        scoped kind scope =
            userType kind scope
                |> Maybe.map (name (Type.toHierarchic kind))
                |> Maybe.withDefault "(a scope written outside the studio)"

        fired =
            case term.trigger of
                WhenCommitted scope ->
                    "When a commitment of type " ++ scoped (OType.TType TType.Commitment) scope ++ " is agreed"

                WhenFulfilled scope ->
                    "When an event of type " ++ scoped (OType.TType TType.Event) scope ++ " fulfils a commitment"

        between =
            (if posixToMillis term.since == 0 then
                ""

             else
                " from " ++ Day.toIso term.since
            )
                ++ (term.ended |> Maybe.map (\ended -> " to " ++ Day.toIso (millisToPosix (posixToMillis ended - aDay))) |> Maybe.withDefault "")

        of_ share =
            percent share.ratio ++ " (rounded to " ++ Rational.display share.roundTo ++ ")"

        base b =
            case b of
                BeforeAdditions ->
                    "of the price before its additions"

                WithAdditions ->
                    "of the price with its additions"

        party who =
            case who of
                TriggerProvider ->
                    "the provider"

                TriggerReceiver ->
                    "the receiver"

                Named uuid ->
                    name (OType.TType TType.Agent) uuid

        does =
            case term.effect of
                AddsToPrice share ->
                    "the price owed in return grows by " ++ of_ share

                Schedules amount ->
                    of_ amount.share ++ " " ++ base amount.base ++ " is " ++ dueOn amount.due

                Creates c ->
                    party c.provider
                        ++ " owes "
                        ++ party c.receiver
                        ++ " a "
                        ++ name (OType.HType HType.CommitmentType) c.type_
                        ++ " of "
                        ++ of_ c.amount.share
                        ++ " "
                        ++ base c.amount.base
                        ++ (c.expressedIn |> Maybe.map (\rt -> ", counted in " ++ name (OType.HType HType.ResourceType) rt) |> Maybe.withDefault "")
                        ++ ", "
                        ++ dueOn c.amount.due
                        ++ (case allBut c.among of
                                Just Nothing ->
                                    ""

                                Just (Just agentType) ->
                                    ", unless one of the two is of type " ++ name (OType.HType HType.AgentType) agentType

                                Nothing ->
                                    ", for some agents only (a scope written outside the studio)"
                           )
    in
    fired ++ between ++ ": " ++ does ++ "."


view : State -> Model -> Element Msg
view s m =
    let
        select : Type -> Maybe Uuid -> (Maybe Uuid -> Msg) -> String -> String -> Element Msg
        select what muuid onInput title explain =
            flatSelect s
                { what = what
                , muuid = muuid
                , onInput = onInput
                , title = title
                , explain = explain
                , empty = "(There is none yet to choose from)"
                , additional = Nothing
                }
                (Dict.filter (\_ ( _, t, _ ) -> t == what) s.types |> Dict.map (\_ ( uuid, _, _ ) -> uuid))

        number validate strid placeholder onInput input =
            RationalInput.inputText
                (\i ->
                    if i == "" then
                        Err ""

                    else
                        validate i
                )
                strid
                (Just placeholder)
                onInput
                input

        whole label =
            String.toInt >> Result.fromMaybe label

        amount =
            [ Radio.view
                { title = "A share of:"
                , options = [ ( WithAdditions, "the price with its additions (a tax included)" ), ( BeforeAdditions, "the price before its additions" ) ]
                , selected = Just m.base
                , msg = InputBase
                }
            , h3 ("Due date: " ++ dueOn m.due)
            , p "Steps from the day the term fires, applied in order. For the 20th of the month after: the end of the month, 1 day later, then the next day 20."
            , wrappedRow [ spacing 10 ]
                [ number (whole "A number of days") "days" "30" InputDays m.days
                , button.secondary (Result.map (AddDays >> AddStep) (whole "Give a number of days" m.days)) "days later"
                , button.secondary (Ok (AddStep EndOfMonth)) "end of the month"
                , number (whole "A day of the month") "dayOfMonth" "20" InputDayOfMonth m.dayOfMonth
                , button.secondary
                    (whole "Give a day of the month" m.dayOfMonth
                        |> Result.andThen
                            (\day ->
                                if day >= 1 && day <= 31 then
                                    Ok (AddStep (NextDayOfMonth day))

                                else
                                    Err "A day of the month is between 1 and 31"
                            )
                    )
                    "next such day of a month"
                , button.secondary (Ok ClearSteps) "no step"
                ]
            ]

        side title selected onSide agent onAgent =
            [ Radio.view
                { title = title
                , options =
                    [ ( TheProvider, "the provider of what fired the term (the seller)" )
                    , ( TheReceiver, "the receiver of what fired the term (the buyer)" )
                    , ( AnAgent, "an agent named here (a State)" )
                    ]
                , selected = Just selected
                , msg = onSide
                }
            , if selected == AnAgent then
                select (OType.TType TType.Agent) agent onAgent "Agent:" "Choose the agent"

              else
                none
            ]
    in
    column [ spacing 15, Font.size size.text.main ] <|
        [ Radio.view
            { title = "What the term does:"
            , options =
                [ ( PriceAddition, "adds a share to the price owed in return (a tax on top of a price)" )
                , ( DueDate, "says when a share of the price is due (30 days, end of the month)" )
                , ( NewCommitment, "creates a commitment between two agents (a tax owed to a State, a tax a State owes back)" )
                ]
            , selected = Just m.kind
            , msg = InputKind
            }
        , Radio.view
            { title = "It fires:"
            , options =
                [ ( Fulfilled, "when an event of a type fulfils a commitment (a delivery, an invoice)" )
                , ( Committed, "when a commitment of a type is agreed (an order)" )
                ]
            , selected = Just m.moment
            , msg = InputMoment
            }
        , case m.moment of
            Fulfilled ->
                select (OType.HType HType.EventType) m.firedBy InputFiredBy "Event type:" "Choose the event type of the goods or the service, not of the payment. The types under it fire the term too."

            Committed ->
                select (OType.HType HType.CommitmentType) m.firedBy InputFiredBy "Commitment type:" "Choose the commitment type of the goods or the service, not of the money owed for them. The types under it fire the term too."
        , row [ spacing 10 ]
            [ text "Share:"
            , number Rational.fromString "ratio" "20% or 0.2" InputRatio m.ratio
            , text "rounded to"
            , number Rational.fromString "roundTo" "0.01" InputRoundTo m.roundTo
            ]
        ]
            ++ (case m.kind of
                    PriceAddition ->
                        []

                    DueDate ->
                        amount

                    NewCommitment ->
                        select (OType.HType HType.CommitmentType) m.commitmentType InputCommitmentType "Commitment created:" "Choose the type of the commitment the term creates"
                            :: side "Owed by:" m.provider InputProvider m.providerAgent InputProviderAgent
                            ++ side "Owed to:" m.receiver InputReceiver m.receiverAgent InputReceiverAgent
                            ++ amount
                            ++ [ select (OType.HType HType.ResourceType) m.expressedIn InputExpressedIn "Counted in:" "Optional: another resource type than the price, converted at the rate of the day (a tax owed in the currency of its State)"
                               , select (OType.HType HType.AgentType) m.notFor InputNotFor "Not for:" "Optional: no commitment is created when one of the two agents is of this type (a private buyer does not recover a tax)"
                               ]
               )
            ++ [ row [ spacing 10 ]
                    [ text "Holds from"
                    , Day.input "termSince" InputSince m.since
                    , text "to"
                    , Day.input "termEnded" InputEnded m.ended
                    , el [ paddingXY 5 0 ] (text "(empty: from the beginning, for ever)")
                    ]
               ]
