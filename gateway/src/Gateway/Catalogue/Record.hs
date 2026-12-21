{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The operations that record what is agreed and what happens: exchanges,
calls on a volume, events with what they fulfil, and the split of a cost.
-}
module Gateway.Catalogue.Record (
    recording,
) where

import Commitment.Commitment (Commitment (..))
import Commitment.Fulfilment (Fulfilment (..))
import CommitmentType.CommitmentType (CommitmentType (..))
import Control.Monad (foldM, unless)
import Data.Aeson (FromJSON)
import Data.Bifunctor (bimap, first)
import Data.Containers.ListUtils (nubOrd)
import Data.Foldable (toList)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import Data.Time.Calendar (Day)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Event.Event (Event (..))
import Expression (Expression)
import GHC.Generics (Generic)
import Gateway.Catalogue.Common (Kind, Quantity, asked, constant, exact, exactly, flowOf, found, instant, kindType, present, unprocessable)
import Gateway.Catalogue.Common qualified as Kind (Kind (..))
import Gateway.Operation (About (..), Closed (..), Operation, Refusal (..), ToSchema, command, derivedUuid)
import Payload (Payload (..))
import Process.Reconcile (Reconciliation (..))
import Rea.Balance qualified as Balance (Sale (..), classOf, stockedBy)
import Rea.Exchange qualified as Exchange (Links (..), links, moved)
import Rea.Process (At (..), By (..), Key (..), split)
import Rea.Rules qualified as Rules
import Rea.State (FulfilmentKey (..), State (..), apply)
import Typed.Type qualified as TType

recording :: [Operation State]
recording = [agreeExchange, addCall, recordEvent, assignEvent, unassignEvent, allocateCost, removeItem]

-- ---------------------------------------------------------------------------
-- What is agreed
-- ---------------------------------------------------------------------------

-- | One side of an exchange: who promises what to whom, and for when.
data Promise = Promise
    { type_ :: UUID
    , provider :: UUID
    , receiver :: UUID
    , resource :: UUID
    , quantity :: Maybe Quantity
    , due :: Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Promise

-- | Where a commitment stands in its agreement.
data Place = Place
    { uuid :: UUID
    , agreed :: Day
    , contract :: Maybe UUID
    , inReturnFor :: Maybe UUID
    }

committed :: State -> Place -> Promise -> Either Refusal Commitment
committed s place promise = do
    flow <- flowOf s promise.resource
    qty <- maybe (computed s promise.type_) (Right . constant) promise.quantity
    pure
        Commitment
            { what = TType.Commitment
            , uuid = place.uuid
            , when = instant promise.due
            , agreed = instant place.agreed
            , qty
            , type_ = promise.type_
            , provider = promise.provider
            , receiver = promise.receiver
            , flow
            , contract = place.contract
            , inReturnFor = place.inReturnFor
            , within = Nothing
            }

{- | The quantity a commitment type computes, for a promise that gives none.
A type that computes none is refused: the promise would be worth one of
anything without anyone having said so.
-}
computed :: State -> UUID -> Either Refusal Expression
computed s u = do
    kind <- found "commitment type" s.commitmentTypes u
    if kind.qty == asked
        then Left (Unprocessable "This promise gives no quantity, and its commitment type computes none.")
        else Right kind.qty

data AgreeExchange = AgreeExchange
    { contract :: UUID
    , agreed :: Day
    , given :: Promise
    , inReturn :: Promise
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AgreeExchange

agreeExchange :: Operation State
agreeExchange =
    command
        About
            { name = "agree_exchange"
            , title = "Record an exchange agreed between two agents"
            , description =
                "Record the two promises of an exchange as clauses of a contract: what is \"given\" (goods, a service, a volume over a season) \
                \and what is promised \"in_return\" (usually money). The price is the ratio of the two quantities: no price is stored. \
                \An order, an invoice line, a subscription are all exchanges. Each promise names its commitment \"type\", its \"provider\" and \"receiver\" agents, \
                \its \"resource\" (the identifier of a resource type, or of one resource such as a lot), its \"quantity\" and the day it is \"due\". \
                \A promise that names a resource type is fulfilled by any resource of that type or of a type under it, and one that names a lot by that lot alone: \
                \a volume agreed for a season names the type of the goods, since the lots that will be delivered are not known yet. \
                \\"due\" is the last day to keep the promise: whatever no term and no call has given an earlier date stays due that day, \
                \so a volume agreed for a season and its return are due at the end of the season. \
                \A promise that gives no \"quantity\" takes the one its commitment type computes (see add_commitment_type): a fee that follows from a scale. \
                \\"agreed\" is the day of the agreement, from which terms such as \"30 % on order\" count. The terms of the contract's type, and tax laws, \
                \then say when parts of the return fall due and what is added to it: do not enter taxes or instalments by hand. \
                \A credit note, or goods sent back, is the same exchange the other way round, with no negative quantity: the buyer hands back what the \
                \credit names and the seller owes the amount of the credit in return. Record the event that hands it back with record_event, under an \
                \event type whose \"hands_over\" is \"rights_back\" (a child of the type of the first event, so that the same taxes apply), and for \
                \the process the cost or the sale was in: its cost or its revenue drops, and the taxes go back by themselves. \
                \A credit that takes nothing back and only lowers a price names a resource type with a quantity of 1, never a lot: \
                \a lot named would be counted as partly gone back. On a service, it names the service. On goods, it names a resource type \
                \made for it (a service such as \"Price reduction\") and not the goods, which would show one unit less in the stock of the buyer. \
                \The first fact written is the commitment given, the second the commitment in return: their \"uuid\" are what events will fulfil."
            }
        ( \context s (i :: AgreeExchange) -> do
            let given = Place{uuid = derivedUuid context "given", agreed = i.agreed, contract = Just i.contract, inReturnFor = Nothing}
            one <- committed s given i.given
            other <- committed s Place{uuid = derivedUuid context "in return", agreed = i.agreed, contract = Just i.contract, inReturnFor = Just given.uuid} i.inReturn
            pure [AddedCommitment one, AddedCommitment other]
        )

data AddCall = AddCall
    { within :: UUID
    , type_ :: UUID
    , quantity :: Quantity
    , agreed :: Day
    , due :: Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AddCall

addCall :: Operation State
addCall =
    command
        About
            { name = "add_call"
            , title = "Record a call on a commitment already agreed"
            , description =
                "Record that a part of a broader commitment is now asked for a given day: a customer calls 4500 kg of the 9000 kg agreed for the season. \
                \\"within\" is the identifier of the broader commitment; the call has the same provider, receiver and resource, and is worth its share \
                \of what was agreed in return. \"type\" is the commitment type of the call, \"quantity\" how much is called, \"agreed\" the day of the call \
                \(the day the customer asks, not the day of the agreement on the volume) and \"due\" the day it is to be delivered. \
                \The call names no contract of its own: it is within the volume, \
                \so the terms of the contract of the volume fire on its delivery. The delivery then fulfils the call, not the volume. \
                \A call has nothing owed in return of its own: the payment of what was called fulfils what is owed in return for the volume, for the amount paid. \
                \The \"uuid\" of the fact written is the call's identifier."
            }
        ( \context s (i :: AddCall) -> do
            whole <- found "commitment" s.commitments i.within
            pure
                [ AddedCommitment
                    Commitment
                        { what = TType.Commitment
                        , uuid = derivedUuid context "call"
                        , when = instant i.due
                        , agreed = instant i.agreed
                        , qty = constant i.quantity
                        , type_ = i.type_
                        , provider = whole.provider
                        , receiver = whole.receiver
                        , flow = whole.flow
                        , contract = Nothing
                        , inReturnFor = Nothing
                        , within = Just i.within
                        }
                ]
        )

-- ---------------------------------------------------------------------------
-- What happens
-- ---------------------------------------------------------------------------

-- | A part of an event that fulfils a commitment.
data Part = Part
    { commitment :: UUID
    , quantity :: Maybe Quantity
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Part

data RecordEvent = RecordEvent
    { type_ :: UUID
    , provider :: UUID
    , receiver :: UUID
    , resource :: UUID
    , quantity :: Maybe Quantity
    , on :: Day
    , fulfils :: Maybe [Part]
    , process :: Maybe UUID
    , classFrom :: Maybe UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed RecordEvent

recordEvent :: Operation State
recordEvent =
    command
        About
            { name = "record_event"
            , title = "Record something that happened"
            , description =
                "Record that, on the day \"on\", the \"provider\" handed a \"quantity\" of a \"resource\" (a resource type, or one resource such as a lot) \
                \over to the \"receiver\": a shipment, a delivery, a payment, a service rendered, goods entering a warehouse. \"type\" is the event type, \
                \which says whether rights or the thing itself change hands; a delivery from a warehouse is two events, the rights from the seller and the goods \
                \from the warehouse keeper. \"fulfils\" lists the commitments this event fulfils and for how much each, in the unit of the commitment: \
                \leave the \"quantity\" of a part out to fulfil the commitment for all that fits, that is what the event has left once the quantities said for the other parts are taken off, up to what is left on the commitment \
                \(a payment of 200 € on a fee of 180 € settles 180 € and leaves 20 € that fulfil nothing; a quantity beyond what is left is refused); \
                \one payment can settle several commitments, and what it fulfils can also be said later with assign_event. \
                \Leave the \"quantity\" of the event itself out to hand over exactly what is left on the commitments it fulfils, a tax or an invoice paid in full: \
                \the event then moves all that is left on each commitment named with no quantity, every instalment of it together, plus the quantities said for the others. \
                \To pay one instalment only, give the quantity its row of the schedule shows. \
                \When terms cut a commitment into instalments, they all carry its identifier, and what fulfils it settles the instalment due first, then the next. An event is worth what was promised in return for the part it fulfils, so an event that fulfils \
                \nothing has no value. \"process\" is the process (the deal, the project) the whole event belongs to: its purchases and its sales. \
                \A payment and a movement of goods belong to no process: the first is not a revenue, the second fulfils nothing. \
                \A cost shared between several processes is left out here and split with allocate_cost. The \"uuid\" of the first fact written is the event's identifier. \
                \\"class_from\" is for a sale whose tax follows where the goods are kept and where the buyer is: it names a group type, the table, and \"type\" is then the event type above the classes, \"sale of goods\" above \"sold in France\" and \"sold to another country\". \
                \Each group of that type is a row: it holds what it is for (an article or a family, the buyers by a group or a type, the keepers of the goods by a group or a type) and the one event type its sales are of. \
                \The event is written under the event type of the row that names, on the day, the lot, the receiver and each keeper of the lot at the end of the day before: whoever held some of it without owning it, a warehouse, or the seller itself. A buyer that already took delivery of a part is no keeper. A row for an article goes before the row of its family. \
                \It is refused when the resource is no lot, when no keeper held the lot, when no row fits or when two rows as close give two event types: give the \"type\" itself then, without \"class_from\". \
                \The event keeps the type found: a table or a group corrected later does not move it."
            }
        ( \context s (i :: RecordEvent) -> do
            flow <- flowOf s i.resource
            type_ <- maybe (Right i.type_) (\table -> found "group type" s.groupTypes table *> first unprocessable (Balance.classOf s table Balance.Sale{above = i.type_, provider = i.provider, receiver = i.receiver, what = Balance.stockedBy flow, on = i.on})) i.classFrom
            let u = derivedUuid context "event"
                parts = fromMaybe [] i.fulfils
            quantity <- maybe (allLeft s parts) Right i.quantity
            fulfilled <- fulfilling s u (Right (exact quantity)) parts
            pure $
                AddedEvent Event{what = TType.Event, uuid = u, when = instant i.on, qty = constant quantity, type_, provider = i.provider, receiver = i.receiver, flow}
                    : fulfilled
                        <> [Reconciled Reconciliation{qty = exact quantity, event = u, process} | process <- toList i.process]
        )

{- | What an event moves when it says no quantity: all that is left on the
commitments it fulfils with no quantity, and what it says for the others.
-}
allLeft :: State -> [Part] -> Either Refusal Quantity
allLeft _ [] = Left (InvalidInput "An event with no \"quantity\" hands over what is left on the commitments it fulfils: give \"fulfils\", or the \"quantity\".")
allLeft s parts = do
    unless (length (nubOrd named) == length named) $
        Left (InvalidInput "An event with no \"quantity\" names each commitment it fulfils once, and one is named twice here: a commitment cut into instalments is one commitment, paid for all of them.")
    whole <- sum <$> traverse (\p -> maybe (left p.commitment) (Right . exact) p.quantity) parts
    maybe (Left (Unprocessable "What is left does not write as a decimal number, a third for example: give the \"quantity\" of the event.")) Right (exactly whole)
  where
    named = map (.commitment) parts
    left commitment = do
        still <- first (Unprocessable . Rules.describe) (Rules.leftOf s commitment)
        if still > 0
            then Right still
            else Left (Unprocessable ("Nothing is left to hand over on the commitment " <> UUID.toText commitment <> ": it is fulfilled in full, or the commitments made within it call all it promises, and one of those is to be fulfilled."))

{- | The facts that say which commitments an event fulfils, given what the
event moved. A part of zero or less fulfils nothing, and would still tie the
event to the commitment. A part with no quantity takes all that fits: what
the event has left once the quantities said in the list and what it fulfils
elsewhere are taken off, up to what the commitment can still be fulfilled
for. What the event moved is only read for such a part.
-}
fulfilling :: State -> UUID -> Either Refusal Rational -> [Part] -> Either Refusal [Payload]
fulfilling s event moved parts = snd <$> foldM part (Nothing, []) parts
  where
    named = map (.commitment) parts
    -- what this event already fulfils: the parts named take the place of what was said for their commitments
    already = (Exchange.links s).fulfilledBy event
    elsewhere = sum [f.qty | f <- already, f.commitment `notElem` named]
    replaced commitment = sum [f.qty | f <- already, f.commitment == commitment]
    said = sum [exact q | Part{quantity = Just q} <- parts]
    -- what is left for the parts with no quantity: known from the first of them on
    part (available, written) p = case p.quantity of
        Just q -> (available,) . (written <>) <$> fulfilment p.commitment (exact q)
        Nothing -> do
            free <- maybe ((\whole -> whole - elsewhere - said) <$> moved) Right available
            qty <- first (Unprocessable . Rules.describe) (Rules.room (without p.commitment) p.commitment free)
            if qty > 0
                then (Just (free - qty),) . (written <>) <$> fulfilment p.commitment qty
                else Left (Unprocessable "Nothing fits. Either the commitment can take nothing more: it is fulfilled in full, or the commitments made within it call all it promises, and one of those is to be fulfilled. Or the event has nothing left that fulfils nothing yet.")
    fulfilment commitment qty
        | qty > 0 = Right [Fulfilled Fulfilment{event, commitment, qty}]
        | otherwise = Left (InvalidInput "A part that fulfils a commitment has a quantity above zero. To say that an event does not fulfil a commitment after all, use unassign_event.")
    -- the state once what this event said for that commitment is taken back: the part takes its place
    without commitment = if replaced commitment == 0 then s else apply (Unfulfilled Fulfilment{event, commitment, qty = replaced commitment}) s

data AssignEvent = AssignEvent
    { event :: UUID
    , fulfils :: [Part]
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AssignEvent

assignEvent :: Operation State
assignEvent =
    command
        About
            { name = "assign_event"
            , title = "Say what an event already recorded fulfils"
            , description =
                "Say, after the fact, which commitments an event already recorded fulfils: a payment received before anyone knew what it paid, \
                \the part of a payment left over once a fee was corrected, a delivery matched to its order later. \"event\" is the identifier of the event \
                \and \"fulfils\" lists the commitments with, for each, the whole quantity of this event that fulfils it, in the unit of the commitment: \
                \it takes the place of what was said before for that event and that commitment, and leaves the other commitments of the event as they are. \
                \A payment of 200 € of which 180 € settle a fee, then assigned for 200 € to that fee, settles it for 200 €, not for 380 €. \
                \A part with no \"quantity\" takes all that fits, as in record_event."
            }
        ( \_ s (i :: AssignEvent) ->
            present s (kindType Kind.Event) i.event *> case i.fulfils of
                [] -> Left (InvalidInput "\"fulfils\" names no commitment: nothing would be written. To take back what an event fulfils, use unassign_event.")
                parts -> do
                    event <- found "event" s.events i.event
                    fulfilling s i.event (first unprocessable (Exchange.moved s event)) parts
        )

data UnassignEvent = UnassignEvent
    { event :: UUID
    , commitment :: UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed UnassignEvent

unassignEvent :: Operation State
unassignEvent =
    command
        About
            { name = "unassign_event"
            , title = "Take back what an event fulfils"
            , description =
                "Say that an event does not fulfil a commitment after all: a payment matched to the wrong invoice. \"event\" is the identifier of the event \
                \and \"commitment\" the commitment it no longer fulfils. The event stays, with what else it fulfils; to give the part to another commitment, \
                \use assign_event."
            }
        ( \_ s (i :: UnassignEvent) ->
            maybe (Left (NotFound "This event does not fulfil this commitment.")) (Right . pure . Unfulfilled) (Map.lookup (FulfilmentKey i.event i.commitment) s.fulfilments)
        )

data AllocateCost = AllocateCost
    { event :: UUID
    , heldBy :: Maybe UUID
    , figure :: Maybe Text
    , countedIn :: UUID
    , roundUp :: Bool
    , on :: Day
    , peakUntil :: Maybe Day
    , lotsWithin :: Maybe UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AllocateCost

allocateCost :: Operation State
allocateCost =
    command
        About
            { name = "allocate_cost"
            , title = "Split a cost between the processes whose goods it served"
            , description =
                "Split an event that is a cost (a freight, a week of storage, an insurance: a service received) between processes, in proportion to the goods \
                \of each process that the agent \"held_by\" had on the day \"on\": the agent that had them in its hands, not their owner \
                \(the carrier for a freight, the warehouse keeper for a storage). The goods are counted in the resource type \"counted_in\" (kilos to split by weight, \
                \pallets to split by pallet), through the equivalences of that day; \"round_up\" counts a started unit as a whole one. With \"peak_until\", \
                \each lot counts for its highest count between \"on\" and that day, both included: \"on\" is then the first day of the period. A lot belongs to the process its purchase event was recorded for. \
                \\"lots_within\" keeps only the lots that are in that group on the day counted, or of that resource type: the lots of one container for its freight, \
                \where the carrier holds those of other containers the same day. A lot the holder has, that is kept and that no process took refuses the split, since it would bear none of the cost. \
                \The split is written as one fact per process, each for its part of the quantity of the event (0.25 of a service recorded \
                \with a quantity of 1, for a quarter of the goods), and the cost then enters the cost of each. A lot the holder has, that is kept and that has no equivalence to the unit is reported, \
                \never counted as zero. \
                \Instead of \"held_by\", \"figure\" names a figure the lots carry (set_figure on a lot, from the day it holds): each lot then counts for that figure on the day, \
                \in its own resource type, and for nothing when it never carried one. A figure holds until it is said again: a lot that left the statement is given 0 from that day, \
                \or it keeps its last count. A lot that carries the figure above zero, that is kept and that no process took refuses the split. No event is read: this is the statement a warehouse keeper sends each week, which says what it invoices its storage on \
                \and is not what the events say it holds. Give exactly one of the two."
            }
        ( \_ s (i :: AllocateCost) -> do
            by <- case (i.heldBy, i.figure) of
                (Just holder, Nothing) -> Right (HeldBy holder)
                (Nothing, Just name) -> Right (Figure name)
                (Just _, Just _) -> Left (InvalidInput "A cost is split by what an agent held or by a figure of the lots: give \"held_by\" or \"figure\", not both.")
                (Nothing, Nothing) -> Left (InvalidInput "A cost is split by what an agent held or by a figure of the lots: give \"held_by\" or \"figure\".")
            bimap unprocessable (map Reconciled) $
                split s Key{by, unit = i.countedIn, roundedUp = i.roundUp, at = maybe (OnDay i.on) (PeakBetween i.on) i.peakUntil, among = i.lotsWithin} i.event
        )

-- ---------------------------------------------------------------------------
-- What is taken back
-- ---------------------------------------------------------------------------

data RemoveItem = RemoveItem
    { kind :: Kind
    , id :: UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed RemoveItem

removeItem :: Operation State
removeItem =
    command
        About
            { name = "remove_item"
            , title = "Take an item back"
            , description =
                "Correct a mistake by a fact that takes an item out: an event recorded twice, a commitment entered wrongly, a type nobody uses. \
                \Nothing is erased: the journal keeps the first fact and the one that takes it back. \"kind\" is the kind of the item and \"id\" its identifier: \
                \an identifier that is not an item of that kind is refused."
            }
        (\_ s (i :: RemoveItem) -> [removal i.kind i.id] <$ present s (kindType i.kind) i.id)

-- | The fact that takes an item of a kind out of the state.
removal :: Kind -> UUID -> Payload
removal kind = case kind of
    Kind.Resource -> RemovedResource
    Kind.Event -> RemovedEvent
    Kind.Agent -> RemovedAgent
    Kind.Commitment -> RemovedCommitment
    Kind.Contract -> RemovedContract
    Kind.Process -> RemovedProcess
    Kind.Group -> RemovedGroup
    Kind.ResourceType -> RemovedResourceType
    Kind.EventType -> RemovedEventType
    Kind.AgentType -> RemovedAgentType
    Kind.CommitmentType -> RemovedCommitmentType
    Kind.ContractType -> RemovedContractType
    Kind.ProcessType -> RemovedProcessType
    Kind.GroupType -> RemovedGroupType
