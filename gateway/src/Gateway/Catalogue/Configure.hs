{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The operations that lay down a configuration: types, the items that
exist before anything happens, the terms of contract types and what a
resource type is worth in another.
-}
module Gateway.Catalogue.Configure (
    configuring,
) where

import Agent.Agent qualified as Agent
import AgentType.AgentType qualified as AgentType
import CommitmentType.CommitmentType qualified as CommitmentType
import Contract.Contract qualified as Contract
import ContractType.ContractType (ContractType (..))
import ContractType.Term (Amount (Amount), Creation (Creation), DueStep, Effect (..), Party (TriggerProvider, TriggerReceiver), Share (Share), Term (Term), Trigger (..))
import ContractType.Term qualified as Term
import Control.Monad (unless)
import Data.Aeson (FromJSON)
import Data.Data (toConstr)
import Data.List (find)
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import Data.Time.Calendar (Day)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import EventType.EventType qualified as EventType
import Expression.Unary qualified as U
import GHC.Generics (Generic)
import Gateway.Catalogue.Common (Quantity, agentKind, asked, commitmentKind, eventKind, exact, found, instant, namedBy, naming, processKind, resourceKind, resourceTypeKind, single)
import Gateway.Catalogue.Group (Factor, productOf, roundedBy, roundedByFigure, stepFigure)
import Gateway.Operation (About (..), Closed (..), Context, Operation, Refusal (..), ToSchema, command, derivedUuid, partOf)
import Hierarchy.Type qualified as HType
import Payload (Payload (AddedAgent, AddedAgentType, AddedCommitmentType, AddedContract, AddedContractType, AddedEventType, AddedProcess, AddedProcessType, AddedResource, AddedResourceType, DefinedEquivalence))
import Process.Process qualified as Process
import ProcessType.ProcessType qualified as ProcessType
import Rea.Hierarchy (isAscendantOf)
import Rea.State (State (..))
import Resource.Resource qualified as Resource
import ResourceType.Equivalence (Equivalence (Equivalence))
import ResourceType.ResourceType qualified as ResourceType
import Scope (Scope (Anything, HasType, HasUserType, Not))
import Type (Type (..))
import Typed.Type qualified as TType

configuring :: [Operation State]
configuring =
    [ addType
    , addEventType
    , addCommitmentType
    , addContractType
    , addItem
    , addResource
    , addPriceAddition
    , addPaymentTerm
    , addCreatedCommitment
    , addTax
    , removeTerm
    , endTerm
    , defineEquivalence
    ]

-- ---------------------------------------------------------------------------
-- Types
-- ---------------------------------------------------------------------------

-- | The types that are only a name in a hierarchy.
data Plain = AgentType | ResourceType | ProcessType
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Plain

data AddType = AddType
    { kind :: Plain
    , name :: Text
    , parent :: Maybe UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AddType

addType :: Operation State
addType =
    command
        About
            { name = "add_type"
            , title = "Add an agent type, a resource type or a process type"
            , description =
                "Add a type that is only a name in a hierarchy. An agent type says what kind of participant an agent is (a company, a State, a person). \
                \A resource type is anything that is counted: a currency, a good, a service, a unit such as the pallet. \
                \A process type is a kind of activity whose costs and revenues are followed together (a deal, a project). \
                \\"parent\" is the identifier of the broader type, when there is one. The identifier of the new type is the \"uuid\" of the first fact written."
            }
        ( \context s (i :: AddType) ->
            let u = derivedUuid context "type"
             in case i.kind of
                    AgentType -> AddedAgentType (AgentType.AgentType HType.AgentType u i.parent) `namedBy` naming s (HType HType.AgentType) u i.name
                    ResourceType -> AddedResourceType (ResourceType.ResourceType HType.ResourceType u i.parent) `namedBy` naming s resourceTypeKind u i.name
                    ProcessType -> AddedProcessType (ProcessType.ProcessType HType.ProcessType u i.parent mempty) `namedBy` naming s (HType HType.ProcessType) u i.name
        )

-- | What the events of a type hand over.
data HandsOver = Rights | Control | RightsBack
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed HandsOver

data AddEventType = AddEventType
    { name :: Text
    , parent :: Maybe UUID
    , handsOver :: HandsOver
    , providers :: Maybe UUID
    , receivers :: Maybe UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AddEventType

addEventType :: Operation State
addEventType =
    command
        About
            { name = "add_event_type"
            , title = "Add an event type"
            , description =
                "Add a kind of event. \"hands_over\" says what its events move from the provider to the receiver: \"rights\" when ownership changes hands \
                \(a sale, a purchase, a payment, a service rendered), \"control\" when only the thing itself does (loading on a ship, entering a warehouse, leaving it), \
                \\"rights_back\" when ownership goes back to who had handed it over (goods returned, a service credited by a credit note). \
                \What an agent owns and what it holds are counted apart from the first two; what is handed back counts as owned, \
                \and a deal takes it off its cost or its revenue instead of reading it as a sale or a purchase. \
                \\"providers\" and \"receivers\" are identifiers of agent types: when given, only agents of that type may provide or receive. \
                \Terms of contracts and tax rules fire on event types, so two events that are taxed or scheduled differently need two types, \
                \usually two children of the same parent. The identifier of the new type is the \"uuid\" of the first fact written."
            }
        ( \context s (i :: AddEventType) ->
            let u = derivedUuid context "event type"
             in AddedEventType
                    EventType.EventType
                        { what = HType.EventType
                        , uuid = u
                        , parent = i.parent
                        , providers = among i.providers
                        , receivers = among i.receivers
                        , resources = Anything
                        , createResource = False
                        , qty = single
                        , transfers = case i.handsOver of
                            Rights -> EventType.Rights
                            RightsBack -> EventType.RightsBack
                            Control -> EventType.Control
                        }
                    `namedBy` naming s (HType HType.EventType) u i.name
        )

data AddCommitmentType = AddCommitmentType
    { name :: Text
    , parent :: Maybe UUID
    , providers :: Maybe UUID
    , receivers :: Maybe UUID
    , quantity :: Maybe [Factor]
    , roundTo :: Maybe Quantity
    , roundToFigure :: Maybe Factor
    , rounding :: Maybe Rounding
    , replaces :: Maybe UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AddCommitmentType

-- | Which multiple of the step a computed quantity is brought to.
data Rounding = Nearest | Up | Down
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Rounding

way :: Rounding -> U.Way
way = \case
    Nearest -> U.Nearest
    Up -> U.Up
    Down -> U.Down

addCommitmentType :: Operation State
addCommitmentType =
    command
        About
            { name = "add_commitment_type"
            , title = "Add a commitment type"
            , description =
                "Add a kind of promise: an order of goods, money owed, a volume agreed for a season, a call on such a volume, a tax owed. \
                \\"providers\" and \"receivers\" are identifiers of agent types: when given, only agents of that type may promise or be promised. \
                \Terms of contracts can fire when a commitment of a type is agreed. \
                \\"quantity\" is for a promise whose amount follows from a rule, not from each agreement: a fee that is the index of the member's step times \
                \the rate of the member's kind of employment. It is a list of factors multiplied together. A factor is either {\"from\": \"number\", \"number\": 0.5}, \
                \or {\"from\": \"figure\", \"figure\": the name given in set_figure, \"of\": \"provider\" or \"receiver\", \"group_type\": the group type of the group \
                \that carries the figure}: the figure is read on the group of that type the provider or the receiver of the commitment is in \
                \(the provider of a fee is the member who pays it). A figure set on the provider or the receiver itself, \
                \for a fee that is a share of the member's own income, is {\"from\": \"own_figure\", \"figure\": its name, \"of\": \"provider\" or \"receiver\"}. \
                \\"round_to\" rounds that computed quantity to the nearest multiple of a step, a half going away from zero: 1 for a fee in whole euros \
                \(202.50 becomes 203), 0.01 for the cent. It is given only with \"quantity\". \
                \\"round_to_figure\" takes its place when the step changes from a day, fees counted to the cent until 2027 and in whole euros from 2028: \
                \it is one factor that is a figure, written like those of \"quantity\", and the step is the value of that figure on the day the promise \
                \is agreed. Set the figure with set_figure, 0.01 from the beginning then 1 with \"since\" 2028-01-01, on what carries it: \
                \the one who is owed every fee ({\"from\": \"own_figure\", \"figure\": \"Fee step\", \"of\": \"receiver\"}), or a group. \
                \A promise agreed on a day the figure has no value, or the value zero, has no quantity, and says so. \
                \Nothing refuses a figure below zero: it rounds \"up\" for \"down\" and \"down\" for \"up\", so set the step above zero. \
                \\"rounding\" says which multiple is taken, and is given only with \"round_to\" or \"round_to_figure\": \"nearest\" when left out, \"up\" for a fee \
                \rounded up to the next euro (202.01 becomes 203), \"down\" for the one below (202.99 becomes 202). \
                \agree_exchange then takes this quantity when a promise of this type gives none. Leave \"quantity\" out for an ordinary type. \
                \\"replaces\" corrects a commitment type already entered, a rule that lacked its rounding or read the wrong figure: give its identifier \
                \and say the whole type again, name included: what is left out is forgotten, so a \"parent\" left out puts the type under none, \
                \and the terms that fire on the type above no longer reach it. Only \"providers\" and \"receivers\" are kept when left out, so that a correction never opens the type to every agent; list_items shows them under \"rule\". \
                \It keeps its identifier, and the resources it was limited to elsewhere. A promise takes the rule of its type at the moment it is written to the journal, whatever the day it is agreed, \
                \and keeps it: those already written stay as they were, those written afterwards follow the corrected rule. \
                \The identifier of the new type is the \"uuid\" of the first fact written."
            }
        ( \context s (i :: AddCommitmentType) -> do
            before <- traverse (found "commitment type" s.commitmentTypes) i.replaces
            let u = maybe (derivedUuid context "commitment type") (.uuid) before
                -- said again without who may give or receive, a type keeps those it had: a correction must not open it to every agent
                who side = maybe (maybe (among Nothing) side before) (among . Just)
            sequence_
                [ Left (InvalidInput "\"parent\" is the type said again, or a type under it: a type cannot be put under itself.")
                | Just parent <- [i.parent]
                , Just old <- [before]
                , isAscendantOf s parent old.uuid
                ]
            rounded <- case (i.roundTo, i.roundToFigure) of
                (Nothing, Nothing) -> Right Nothing
                (Just step, Nothing) -> Right (Just (`roundedBy` step))
                (Nothing, Just step) -> Just . roundedByFigure <$> stepFigure step
                (Just _, Just _) -> Left (InvalidInput "\"round_to\" is a step that never changes and \"round_to_figure\" one that is read from a figure: give one of the two.")
            quantity <- case (i.quantity, rounded, i.rounding) of
                (Nothing, Nothing, Nothing) -> Right asked
                (Nothing, Just _, _) -> Left (InvalidInput "\"round_to\" and \"round_to_figure\" round a computed quantity: give \"quantity\" with one of them, or leave them out.")
                (_, Nothing, Just _) -> Left (InvalidInput "\"rounding\" says which way a computed quantity is rounded to its step: give \"quantity\" and a step with it, \"round_to\" or \"round_to_figure\", or leave it out.")
                (Just factors, step, chosen) -> maybe id ($ maybe U.Nearest way chosen) step <$> productOf factors
            AddedCommitmentType (CommitmentType.CommitmentType HType.CommitmentType u i.parent (who (.providers) i.providers) (who (.receivers) i.receivers) (maybe Anything (.flowscope) before) quantity) `namedBy` naming s (HType HType.CommitmentType) u i.name
        )

-- | The agents of a type, or every agent.
among :: Maybe UUID -> Scope
among = maybe (HasType agentKind) (HasUserType agentKind)

-- | How far the terms of a contract type reach.
data Reach = OwnContracts | EveryExchange
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Reach

data AddContractType = AddContractType
    { name :: Text
    , parent :: Maybe UUID
    , reach :: Reach
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AddContractType

addContractType :: Operation State
addContractType =
    command
        About
            { name = "add_contract_type"
            , title = "Add a contract type"
            , description =
                "Add a kind of contract, which carries terms: payment terms, price additions, commitments such as taxes. It starts with no term; add them with \
                \add_payment_term, add_price_addition and add_created_commitment, or with add_tax for a tax invoiced on top of a price. \"reach\" says where its terms apply: \"own_contracts\" for the contracts of this type \
                \(the general terms of sale of a company), \"every_exchange\" for every exchange of the journal whatever its contract (a tax law). \
                \The identifier of the new type is the \"uuid\" of the first fact written."
            }
        ( \context s (i :: AddContractType) ->
            let u = derivedUuid context "contract type"
                reach = case i.reach of
                    OwnContracts -> Term.OwnContracts
                    EveryExchange -> Term.EveryExchange
             in AddedContractType (ContractType HType.ContractType u i.parent [] reach) `namedBy` naming s (HType HType.ContractType) u i.name
        )

-- ---------------------------------------------------------------------------
-- Items
-- ---------------------------------------------------------------------------

-- | The items that are only a name and a type.
data Whole = Agent | Contract | Process
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Whole

data AddItem = AddItem
    { kind :: Whole
    , name :: Text
    , type_ :: UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AddItem

addItem :: Operation State
addItem =
    command
        About
            { name = "add_item"
            , title = "Add an agent, a contract or a process"
            , description =
                "Add an agent (a company, a State, a person: anyone who provides or receives), a contract (an agreement whose commitments are its clauses, \
                \and whose type carries its terms) or a process (one activity whose costs and revenues are followed together: one deal, one project). \
                \\"type\" is the identifier of its type, of the matching kind. The identifier of the new item is the \"uuid\" of the first fact written."
            }
        ( \context s (i :: AddItem) ->
            let u = derivedUuid context "item"
             in case i.kind of
                    Agent -> AddedAgent (Agent.Agent TType.Agent u i.type_) `namedBy` naming s agentKind u i.name
                    Contract -> AddedContract (Contract.Contract TType.Contract u i.type_) `namedBy` naming s (TType TType.Contract) u i.name
                    Process -> AddedProcess (Process.Process TType.Process u i.type_) `namedBy` naming s processKind u i.name
        )

data AddResource = AddResource
    { name :: Text
    , type_ :: UUID
    , quantity :: Quantity
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AddResource

addResource :: Operation State
addResource =
    command
        About
            { name = "add_resource"
            , title = "Add a resource told apart from the others of its type"
            , description =
                "Add one resource that must be followed on its own: a lot, a batch, a machine. \"type\" is the identifier of its resource type and \"quantity\" \
                \how much of that type it is made of (a lot of 18000 kg). What is only counted, like money, needs no resource: events and commitments name its type. \
                \The identifier of the new resource is the \"uuid\" of the first fact written."
            }
        ( \context s (i :: AddResource) ->
            let u = derivedUuid context "resource"
             in AddedResource (Resource.Resource TType.Resource u i.type_ (exact i.quantity)) `namedBy` naming s resourceKind u i.name
        )

-- ---------------------------------------------------------------------------
-- Terms
-- ---------------------------------------------------------------------------

-- | When a term fires.
data Moment = Committed | Fulfilled
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Moment

-- | What fires a term: a commitment of a type agreed, or an event of a type fulfilling a commitment.
data Fires = Fires
    { when :: Moment
    , type_ :: UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Fires

trigger :: Fires -> Trigger
trigger fires = case fires.when of
    Committed -> WhenCommitted (HasUserType commitmentKind fires.type_)
    Fulfilled -> WhenFulfilled (HasUserType eventKind fires.type_)

-- | One step from a day to a due date.
data StepKind = AddDays | EndOfMonth | NextDayOfMonth
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed StepKind

data Step = Step
    { step :: StepKind
    , count :: Maybe Int
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Step

dueStep :: Step -> Either Refusal DueStep
dueStep s = case s.step of
    AddDays -> Term.AddDays <$> counted
    NextDayOfMonth -> counted >>= \day -> if day >= 1 && day <= 31 then Right (Term.NextDayOfMonth day) else Left (InvalidInput "The \"count\" of a \"next_day_of_month\" step is a day of the month, from 1 to 31.")
    EndOfMonth -> maybe (Right Term.EndOfMonth) (const (Left (InvalidInput "An \"end_of_month\" step takes no \"count\"."))) s.count
  where
    counted = maybe (Left (InvalidInput "An \"add_days\" or \"next_day_of_month\" step needs a \"count\".")) Right s.count

-- | Who provides or receives what a term creates.
data Side = Provider | Receiver | Named
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Side

data Who = Who
    { who :: Side
    , agent :: Maybe UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Who

party :: Who -> Either Refusal Party
party w = case (w.who, w.agent) of
    (Provider, Nothing) -> Right TriggerProvider
    (Receiver, Nothing) -> Right TriggerReceiver
    (Named, Just named) -> Right (Term.Named named)
    (Named, Nothing) -> Left (InvalidInput "A party that is \"named\" needs the identifier of its \"agent\".")
    (Provider, Just _) -> Left (InvalidInput "A party that is the \"provider\" of what fired the term takes no \"agent\".")
    (Receiver, Just _) -> Left (InvalidInput "A party that is the \"receiver\" of what fired the term takes no \"agent\".")

-- | What an amount is a share of.
data Base = BeforeAdditions | WithAdditions
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Base

valueBase :: Base -> Term.Base
valueBase = \case
    BeforeAdditions -> Term.BeforeAdditions
    WithAdditions -> Term.WithAdditions

-- | The days between which a term holds, and the term it takes the place of when it corrects one.
data Holds = Holds
    { since :: Maybe Day
    , ended :: Maybe Day
    , replaces :: Maybe UUID
    }

{- | The contract type with one more term, or with a term said again: it
then keeps its identifier and its place, so that what it created keeps its
own. A term with no first day holds from the beginning of the journal, and
one with a last day holds through that day: the ontology wants the first
instant it no longer holds.
-}
withTerm :: Context -> State -> UUID -> Fires -> Holds -> Effect -> Either Refusal [Payload]
withTerm context s contractType fires holds effect = do
    case holds.replaces of
        Nothing -> (\known -> [AddedContractType known{terms = known.terms <> [held fires holds (derivedUuid context "term") effect]}]) <$> found "contract type" s.contractTypes contractType
        Just corrected -> do
            (known, old, others) <- termOf s contractType corrected
            unless (wholeOf known.terms corrected == [corrected]) $
                Left (InvalidInput "\"replaces\" names one of the three terms of a tax entered by add_tax: say the tax again with add_tax, so that the three keep one rate.")
            unless (toConstr old.effect == toConstr effect) $
                Left (InvalidInput "\"replaces\" names a term of another kind: a term is said again by the operation that added it.")
            pure [AddedContractType known{terms = others [held fires holds corrected effect]}]

{- | The terms that go together with a term: the three of a tax entered in
one gesture, whichever of them is named, or the term alone. The second and
third terms of a tax take their identifiers from the first.
-}
wholeOf :: [Term] -> UUID -> [UUID]
wholeOf terms named = fromMaybe [named] (find (elem named) [tax | t <- known, let tax = t : taxParts t, all (`elem` known) tax])
  where
    known = map (.uuid) terms

-- | The identifiers of what the seller owes the State and of what the buyer recovers, in the tax its first term names.
taxParts :: UUID -> [UUID]
taxParts tax = [partOf tax "owed to the State", partOf tax "recovered by the buyer"]

-- | A term with its identifier, what fires it and the days between which it holds.
held :: Fires -> Holds -> UUID -> Effect -> Term
held fires holds u = Term u (trigger fires) (maybe 0 instant holds.since) (instant . succ <$> holds.ended)

whatFires :: Text
whatFires =
    "\"on\" says what fires the term: {\"when\": \"committed\", \"type\": a commitment type} when a commitment of that type is agreed, \
    \or {\"when\": \"fulfilled\", \"type\": an event type} when an event of that type fulfils a commitment. \
    \Either way the term acts on what is promised in return for that commitment: name the commitment type of the order of the goods or the service, \
    \or the event type of their delivery, not the type of the money owed for them nor a resource type. A term on a type fires for the types under it too. \
    \The term holds for what happens from the day \"since\" (from the beginning when absent) to the day \"ended\", that day included \
    \(for ever when absent). \
    \\"replaces\" corrects a term already entered, a wrong rate or a wrong due date: give the identifier of that term \
    \(list_items gives the terms of each contract type) and say the whole term again as it should be, in the operation that added it, \
    \\"since\" and \"ended\" included: left out, they are forgotten, and \"ended\" is the last day, the day before the one list_items shows. \
    \It keeps its identifier, and so does what it created: a payment already assigned stays assigned. It is refused when an event fulfils \
    \a commitment the term said again would no longer create, or would make owed by another agent, to another, or in another resource type. "

howDue :: Text
howDue =
    "\"due\" is the list of steps from the day the term fires to the due date, applied in order: {\"step\": \"add_days\", \"count\": 30}, \
    \{\"step\": \"end_of_month\"}, {\"step\": \"next_day_of_month\", \"count\": 15}. An empty list makes it due the day the term fires. \
    \\"next_day_of_month\" keeps a day that is already that day of the month, and stays in the month when that day is still to come: \
    \from 14 March the next 20th is 20 March. For a day of the month after, go to its first day before: \
    \{\"step\": \"end_of_month\"}, {\"step\": \"add_days\", \"count\": 1}, {\"step\": \"next_day_of_month\", \"count\": 20} gives 20 April. \
    \A term fires on the day the event happened, or on the day the commitment was agreed: a service invoiced the month after it was rendered, \
    \whose tax belongs to the month of the invoice, is recorded as one event on the day of its invoice. "

data AddPriceAddition = AddPriceAddition
    { contractType :: UUID
    , on :: Fires
    , ratio :: Quantity
    , roundTo :: Quantity
    , since :: Maybe Day
    , ended :: Maybe Day
    , replaces :: Maybe UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AddPriceAddition

addPriceAddition :: Operation State
addPriceAddition =
    command
        About
            { name = "add_price_addition"
            , title = "Add a term that adds to the price"
            , description =
                "Add to a contract type a term that raises what is owed in return for what fired it: a tax invoiced on top of the price, which add_tax enters whole in one gesture. \
                \It says what the buyer pays, and nothing of what the seller then owes the State nor of what the State owes a buyer who recovers the tax: \
                \those are terms of their own, add_created_commitment, on the same contract type, and a rate corrected or changed \
                \is corrected or changed on each of them. "
                    <> whatFires
                    <> "\"ratio\" is the share added (0.055 for 5.5 %), taken of what is owed in return before any addition, \
                       \and \"round_to\" the step the addition is rounded to (0.01 for a cent)."
            }
        (\context s (i :: AddPriceAddition) -> withTerm context s i.contractType i.on (Holds i.since i.ended i.replaces) (AddsToPrice (Share (exact i.ratio) (exact i.roundTo))))

data AddPaymentTerm = AddPaymentTerm
    { contractType :: UUID
    , on :: Fires
    , ratio :: Quantity
    , roundTo :: Quantity
    , base :: Base
    , due :: [Step]
    , since :: Maybe Day
    , ended :: Maybe Day
    , replaces :: Maybe UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AddPaymentTerm

addPaymentTerm :: Operation State
addPaymentTerm =
    command
        About
            { name = "add_payment_term"
            , title = "Add a term that says when a part of what is owed falls due"
            , description =
                "Add to a contract type a term that gives a due date to a share of what is owed in return for what fired it. \
                \\"30 % on order, 70 % 45 days after shipment\" is two terms: one fired when the order is committed with ratio 0.3 and no step, \
                \one fired when the shipment event fulfils the order with ratio 0.7 and the step add_days 45. "
                    <> whatFires
                    <> "\"ratio\" is the share of the value of what fired the term, rounded to \"round_to\". \"base\" says whether that value is taken \
                       \\"before_additions\" or \"with_additions\" (with the taxes added to the price). \
                       \A term only counts the additions fired by the same thing as itself: for a price \"payable 30 days after the invoice, tax included\", \
                       \fire the term on the event type that fires the tax. A credit note recorded under a type below that one would fire the term too, from its own day: \
                       \put a credit note on a contract of a type without these terms, with its due date entered. "
                    <> howDue
                    <> "What no term gives a due date to falls due on the date of the commitment itself: so does a tax fired by something else than the term."
            }
        ( \context s (i :: AddPaymentTerm) -> do
            steps <- traverse dueStep i.due
            withTerm context s i.contractType i.on (Holds i.since i.ended i.replaces) (Schedules (Amount (Share (exact i.ratio) (exact i.roundTo)) (valueBase i.base) steps))
        )

data AddCreatedCommitment = AddCreatedCommitment
    { contractType :: UUID
    , on :: Fires
    , type_ :: UUID
    , provider :: Who
    , receiver :: Who
    , ratio :: Quantity
    , roundTo :: Quantity
    , base :: Base
    , due :: [Step]
    , expressedIn :: Maybe UUID
    , notForType :: Maybe UUID
    , since :: Maybe Day
    , ended :: Maybe Day
    , replaces :: Maybe UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AddCreatedCommitment

addCreatedCommitment :: Operation State
addCreatedCommitment =
    command
        About
            { name = "add_created_commitment"
            , title = "Add a term that creates a commitment"
            , description =
                "Add to a contract type a term that makes someone owe something new each time it fires: a tax owed to a State by the seller, \
                \the same tax owed by the State to a buyer who recovers it, a commission. Nothing is written when it fires: the commitment is computed, \
                \shows in the schedule with its own identifier, and is fulfilled like any other. \
                \A tax invoiced with what is sold is entered in one gesture by add_tax. Entered by hand, it has two sides, and both are entered whoever you act for: one term where the provider owes the State, \
                \one where the State owes the receiver who recovers it. A credit note swaps the two parties, so the same two terms take the tax back \
                \on each side; with one term only, it would take back the side nobody entered and leave the other as it was. "
                    <> whatFires
                    <> "\"type\" is the commitment type of what is created. \"provider\" and \"receiver\" say who owes and who is owed: \
                       \{\"who\": \"provider\"} or {\"who\": \"receiver\"} for the provider or the receiver of what fired the term, \
                       \{\"who\": \"named\", \"agent\": an agent} for a fixed agent such as a State. \
                       \\"ratio\" is the share of the value of what fired the term, rounded to \"round_to\", and \"base\" says whether that value is taken \
                       \\"before_additions\" or \"with_additions\". "
                    <> howDue
                    <> "\"expressed_in\" is a resource type to convert the amount into at the rate of the day (a tax owed in the currency of the State); \
                       \when absent the amount stays in the resource type of the value. \
                       \\"not_for_type\" is an agent type: the commitment is then not created when the party taken from what fired the term \
                       \(its \"provider\" or its \"receiver\", never a named agent) has that type or one under it. A buyer who cannot recover a tax, \
                       \a private person, is how it is used: give both terms of the tax the type of those who cannot (the persons). \
                       \The State then owes nothing to a person who buys, and on a credit note that person owes nothing back to the State, \
                       \while the seller's side goes both ways as long as the seller is not of that type. \
                       \The type an agent has now is the one read, whatever the day of the sale."
            }
        ( \context s (i :: AddCreatedCommitment) -> do
            steps <- traverse dueStep i.due
            provider <- party i.provider
            receiver <- party i.receiver
            let amount = Amount (Share (exact i.ratio) (exact i.roundTo)) (valueBase i.base) steps
            case (provider, receiver, i.notForType) of
                (Term.Named _, Term.Named _, Just _) -> Left (InvalidInput "\"not_for_type\" is about the party taken from what fired the term, and both parties here are named: it would change nothing.")
                _ -> Right ()
            withTerm context s i.contractType i.on (Holds i.since i.ended i.replaces) (Creates (Creation i.type_ provider receiver amount i.expressedIn (maybe Anything (Not . HasUserType (TType TType.Agent)) i.notForType)))
        )

data AddTax = AddTax
    { contractType :: UUID
    , on :: Fires
    , state :: UUID
    , type_ :: UUID
    , rate :: Quantity
    , roundTo :: Quantity
    , due :: [Step]
    , expressedIn :: Maybe UUID
    , notForType :: Maybe UUID
    , since :: Maybe Day
    , ended :: Maybe Day
    , replaces :: Maybe UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AddTax

addTax :: Operation State
addTax =
    command
        About
            { name = "add_tax"
            , title = "Add a tax invoiced on top of a price"
            , description =
                "Add to a contract type, a tax law, the three terms of a tax invoiced with what is sold, at one rate: the buyer pays it on top of the price, \
                \the seller owes it to the State, and the State owes it back to the buyer who recovers it. One gesture keeps the three at the same rate; \
                \add_price_addition and add_created_commitment stay for a tax that is not made this way. "
                    <> whatFires
                    <> "\"state\" is the agent that collects the tax, \"type\" the commitment type of the tax owed, \"rate\" the share of the price before any addition \
                       \(0.2 for 20 %), and \"round_to\" the step each amount is rounded to (0.01 for a cent). "
                    <> howDue
                    <> "The same due date holds for what the seller owes and for what the buyer recovers. \
                       \\"expressed_in\" is the resource type the tax is owed in when it is not that of the price: the currency of the State. \
                       \The one step \"round_to\" then rounds the addition in the currency of the price and what is owed in that of the State: \
                       \when the two currencies are not rounded alike, enter the tax term by term instead. \
                       \\"not_for_type\" is an agent type whose members do not recover the tax, private persons for example: the State owes them nothing, \
                       \and they owe the State nothing when a credit note swaps the parties. \
                       \The identifier of the tax is the \"uuid\" of the first of its three terms, in the answer and in list_items: \
                       \give it as \"replaces\" here to correct the three at once. end_term and remove_term, given any of the three, end or take back the whole tax: \
                       \when the rate changes from a day, end the tax with end_term and add the new one with its \"since\"."
            }
        ( \context s (i :: AddTax) -> do
            steps <- traverse dueStep i.due
            known <- found "contract type" s.contractTypes i.contractType
            let share = Share (exact i.rate) (exact i.roundTo)
                -- both sides leave the same agents out: a credit note swaps the parties, and the buyer is then the provider
                owes provider receiver = Creates (Creation i.type_ provider receiver (Amount share Term.BeforeAdditions steps) i.expressedIn (maybe Anything (Not . HasUserType (TType TType.Agent)) i.notForType))
                tax = fromMaybe (derivedUuid context "term") i.replaces
                term = held i.on (Holds i.since i.ended i.replaces)
                three = zipWith term (tax : taxParts tax) [AddsToPrice share, owes TriggerProvider (Term.Named i.state), owes (Term.Named i.state) TriggerReceiver]
                again t = fromMaybe t (find ((== t.uuid) . (.uuid)) three)
            case i.replaces of
                Nothing -> Right [AddedContractType known{terms = known.terms <> three}]
                Just _
                    | all ((`elem` map (.uuid) known.terms) . (.uuid)) three -> Right [AddedContractType known{terms = map again known.terms}]
                    | otherwise -> Left (NotFound ("The contract type " <> UUID.toText i.contractType <> " has no tax with the identifier " <> UUID.toText tax <> ": \"replaces\" takes what add_tax answered, the first of the three terms of a tax."))
        )

data RemoveTerm = RemoveTerm
    { contractType :: UUID
    , term :: UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed RemoveTerm

removeTerm :: Operation State
removeTerm =
    command
        About
            { name = "remove_term"
            , title = "Take a term back from a contract type"
            , description =
                "Take back a term that should not be on a contract type at all: a tax entered twice, a payment rule of another contract type. \
                \\"contract_type\" is the contract type and \"term\" the identifier of the term, which the answer of the operation that added it gives \
                \among the terms of the contract type, and which list_items gives again for the contract types. \
                \The term then never fired: the instalments, the additions and the commitments it made leave the schedule, for the past as for the future. \
                \To correct a term, do not take it back: say it again with \"replaces\" in the operation that added it, and what it created keeps its identifiers. \
                \A term taken back and added again has a new identifier, and so have the commitments \
                \it creates, so a payment unassigned to take the term back is assigned again, with assign_event, to the commitment the schedule then shows. It is refused while an event fulfils a commitment the term created \
                \(a tax already paid): take that back first with unassign_event. \
                \A term of a tax entered by add_tax takes the two others with it: the tax is taken back whole. \
                \A term that was right and stops holding is not a mistake: use end_term."
            }
        ( \_ s (i :: RemoveTerm) -> do
            (known, _, _) <- termOf s i.contractType i.term
            pure [AddedContractType known{terms = filter ((`notElem` wholeOf known.terms i.term) . (.uuid)) known.terms}]
        )

{- | A contract type, one of its terms, and its terms once others are put
in the place of that one.
-}
termOf :: State -> UUID -> UUID -> Either Refusal (ContractType, Term, [Term] -> [Term])
termOf s contractType term = do
    known <- found "contract type" s.contractTypes contractType
    case break ((== term) . (.uuid)) known.terms of
        (before, t : after) -> Right (known, t, \instead -> before <> instead <> after)
        (_, []) -> Left (NotFound ("The contract type " <> UUID.toText contractType <> " has no term with the identifier " <> UUID.toText term <> ". list_items gives the terms of each contract type."))

data EndTerm = EndTerm
    { contractType :: UUID
    , term :: UUID
    , ended :: Maybe Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed EndTerm

endTerm :: Operation State
endTerm =
    command
        About
            { name = "end_term"
            , title = "Say the last day a term of a contract type holds"
            , description =
                "Say that a term stops holding: a tax whose rate changes on 1 January, a payment rule that a new one replaces. \
                \\"contract_type\" is the contract type, \"term\" the identifier of the term (list_items gives the terms of each contract type) \
                \and \"ended\" the last day it holds, that day included. What fired the term up to that day keeps what the term made of it, \
                \with the same identifiers; what fires after that day no longer sees the term. Then add the term that takes over with its \"since\", \
                \the day after: for a rate of 20 % from 1 January 2027, end the term of 10 % on 2026-12-31 and add the one of 20 % since 2027-01-01. \
                \Said again with another day, it moves the last day, and said with no \"ended\" the term holds with no end again. It is refused while an event fulfils a commitment the term created after that day. \
                \A term of a tax entered by add_tax ends the two others with it: the three keep the same days. \
                \A term that was wrong from the start is not ended: it is said again with \"replaces\", or taken back with remove_term if it should not be there at all."
            }
        ( \_ s (i :: EndTerm) -> do
            (known, t, _) <- termOf s i.contractType i.term
            let last_ = instant . succ <$> i.ended
                together = wholeOf known.terms i.term
                ending each = if each.uuid `elem` together then Term each.uuid each.trigger each.since last_ each.effect else each
            unless (all (> t.since) last_) $ Left (InvalidInput "\"ended\" is before the first day this term holds: a term that never held is taken back with remove_term.")
            pure [AddedContractType known{terms = map ending known.terms}]
        )

-- ---------------------------------------------------------------------------
-- Equivalences
-- ---------------------------------------------------------------------------

data DefineEquivalence = DefineEquivalence
    { from :: UUID
    , to :: UUID
    , factor :: Quantity
    , since :: Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed DefineEquivalence

defineEquivalence :: Operation State
defineEquivalence =
    command
        About
            { name = "define_equivalence"
            , title = "Say what a resource type is worth in another"
            , description =
                "Record that, from the day \"since\" on, 1 of the resource type \"from\" is worth \"factor\" of the resource type \"to\": \
                \an exchange rate (1 dollar is worth 0.92 euro), a physical equivalence (1 pallet is 900 kg of a purée, 1 kg of a purée is 1 kilo). \
                \It holds until a later one between the same two types, and is read both ways, but two equivalences are never chained: \
                \dollars to euros and euros to francs do not give dollars to francs. \
                \Said of a resource type, it holds for the types under it that have none of their own with the other type: \
                \the pallet of 900 kg is said once, of the type that is above every purée. Costs in another currency, counts in pallets \
                \and the split of a cost by weight all need the equivalence of their day: a missing one is reported, never counted as zero. The split asks it only of the lots the holder has."
            }
        (\_ _ (i :: DefineEquivalence) -> Right [DefinedEquivalence (Equivalence i.from i.to (exact i.factor) (instant i.since))])
