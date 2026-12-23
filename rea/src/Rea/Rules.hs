{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | What a fact must respect to enter the journal, beyond what the types of
@message@ and their decoders already say: everything that depends on the
facts accepted before it (ADR 0018). A fact is checked against the state
those facts make.
-}
module Rea.Rules (
    Refusal (..),
    describe,
    check,
    checkFrom,
    checkMessage,
    holding,
    room,
    leftOf,
    typeKind,
) where

import Agent.Agent (Agent (..))
import AgentType.AgentType (AgentType (..))
import Commitment.Commitment (Commitment (..))
import Commitment.Fulfilment (Fulfilment (..))
import CommitmentType.CommitmentType (CommitmentType (..))
import Contract.Contract (Contract (..))
import ContractType.ContractType (ContractType (..))
import ContractType.Term (Creation (..), Effect (..), Party (..), Term (..), Trigger (..))
import Control.Applicative ((<|>))
import Control.Monad (foldM_, mfilter)
import Data.Bifunctor (first)
import Data.Containers.ListUtils (nubOrd)
import Data.Foldable (find, for_, toList, traverse_)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (listToMaybe, maybeToList)
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as T
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Event.Event (Event (..))
import EventType.EventType (EventType (..))
import Flow (Flow (..))
import Group.Group (Group (..))
import Group.Link (Link (..))
import GroupType.GroupType (GroupType (..))
import Hierarchy.Type qualified as HType
import Message (Message, metadata, payload)
import Metadata (Metadata (..))
import Payload (Payload (..))
import Process.Process (Process (..))
import Process.Reconcile (Reconciliation (..))
import ProcessType.ProcessType (ProcessType (..))
import Rea.Calendar (dayOf)
import Rea.Eval (decimal)
import Rea.Exchange (FollowUp (..), Links (..), followUp, fulfilledOf, links, lookupCommitment)
import Rea.Exchange qualified as Exchange
import Rea.Hierarchy (groupsOn, isAscendantOf)
import Rea.Problem (Problem)
import Rea.Problem qualified as Problem
import Rea.Scope (member)
import Rea.State (Entry (..), State (..), apply, identifierKey, named)
import Rea.Status (carriedByNo, counted, countedBut, countsIn, needs, proposed)
import Rea.Terms (Created (..), Outcome (..), addedTo, createdFrom, outcomes, outcomesWithDoubts, readFrom)
import Resource.Resource (Resource (..))
import ResourceType.Equivalence (Equivalence (..))
import ResourceType.ResourceType (ResourceType (..))
import Scope (Scope (..))
import Status (Answer (..), Born (..), Mark (..), Status (..))
import Type (Type (..))
import Typed.Type qualified as TType
import Value.Value qualified as Value (Value (..))

-- | Why a fact is refused. Each reason carries the identifiers its sentence names.
data Refusal
    = -- | the fact names an item of that kind that is not in the journal
      Unknown Type UUID
    | -- | the fact needs an item of the first kind, and that item is of the second
      WrongKind Type UUID Type
    | -- | that agent is not among those the type, named second, lets provide
      ProviderOutOfScope UUID UUID
    | -- | that agent is not among those the type, named second, lets receive
      ReceiverOutOfScope UUID UUID
    | -- | that resource or resource type is not among those the type, named second, lets flow
      ResourceOutOfScope UUID UUID
    | -- | that commitment promises the thing named last, and the event moves the one named second
      FulfilledInAnotherKind UUID UUID UUID
    | -- | that commitment would be fulfilled that much beyond what it promises
      FulfilledBeyondPromise UUID Rational
    | -- | the same as far as its promise is known: that problem kept a term from being computed, which may add to its price
      FulfilledBeyondKnownPromise UUID Rational Problem
    | -- | what is left of that commitment is asked for while a term in doubt may add to its promise
      LeftInDoubt UUID Problem
    | -- | the commitments made within that one would promise that much more than it does
      CalledBeyondPromise UUID Rational
    | -- | a quantity the check needs cannot be computed
      Uncomputable Problem
    | -- | that commitment already has a partner: it is given in return for one, or one is given in return for it
      AlreadyPaired UUID
    | -- | a status is said of that item, of a kind that has none
      NoStatus UUID Type
    | -- | a status is said of that item, which is not in the journal
      MarkedUnknown UUID
    | -- | that item cannot count, for the reason it could not be entered now
      CannotCount UUID Refusal
    | -- | that event fulfils that commitment, which is cancelled
      FulfilsCancelled UUID UUID
    | -- | a message that enters with a status says the status of an item
      SaysAStatus
    | -- | a message entered as proposed changes what counts
      OnlyProposes
    | -- | that commitment would count while its contract, named second, does not
      NeedsWhatDoesNotCount UUID UUID
    | -- | that item cannot stop counting, for the reason it could not be taken back
      StillCounted UUID Refusal
    | -- | that commitment names itself as what it is given in return for
      InReturnForItself UUID
    | -- | that commitment would be made within itself, directly or not
      WithinItself UUID
    | -- | that item of that kind is removed while the item named last still names it, or still fulfils it
      StillInUse Type UUID UUID
    | -- | the fact would undo that commitment, which a term created, or make of it another debt, while something fulfils it
      UndoesFulfilled UUID
    | -- | that item is taken out of that group from a day it is not in it
      NotInGroup UUID UUID
    | -- | the message is written by that agent, who is not in the journal
      UnknownAuthor UUID
    deriving (Eq, Show)

-- | The reason of a refusal, for the person or the AI agent who has to correct the fact.
describe :: Refusal -> Text
describe = \case
    Unknown kind u -> "This fact names the " <> kindWords kind <> " " <> text u <> ", which is not in the journal. Add it first, or correct the identifier."
    WrongKind kind u actual -> "This fact names " <> text u <> " as its " <> kindWords kind <> ", but that item is of another kind: " <> kindWords actual <> "."
    ProviderOutOfScope agent kind -> "The agent " <> text agent <> " cannot be the provider here: the type " <> text kind <> " does not let it provide. Name a provider that type allows, or use another type."
    ReceiverOutOfScope agent kind -> "The agent " <> text agent <> " cannot be the receiver here: the type " <> text kind <> " does not let it receive. Name a receiver that type allows, or use another type."
    ResourceOutOfScope item kind -> "The resource or resource type " <> text item <> " cannot flow here: the type " <> text kind <> " does not allow it. Name one that type allows, or use another type."
    FulfilledInAnotherKind c moved promised -> "The commitment " <> text c <> " promises " <> text promised <> ", and an event that fulfils it moves " <> text moved <> ": an event fulfils a commitment with the resource it promises or, when it promises a type, with a thing of that type. Name the commitment the event answers, or have the event move what was promised."
    FulfilledBeyondPromise c excess -> "The commitment " <> text c <> " would be fulfilled " <> decimal excess <> " beyond what it promises. Lower the quantity fulfilled, or take back an event that already fulfils it."
    FulfilledBeyondKnownPromise c excess problem -> "The commitment " <> text c <> " would be fulfilled " <> decimal excess <> " beyond what it is known to promise. A term could not be computed, and it may add to that promise: correct this first. " <> Problem.describe problem
    CalledBeyondPromise c excess -> "The commitments made within the commitment " <> text c <> " would promise " <> decimal excess <> " more than it does. Lower the quantity, or agree on a further commitment and make these within it."
    LeftInDoubt c problem -> "What is left on the commitment " <> text c <> " is not known: a term could not be computed, and it may add to what the commitment promises. Give the quantity, or correct this first. " <> Problem.describe problem
    Uncomputable problem -> Problem.describe problem
    AlreadyPaired c -> "The commitment " <> text c <> " already has a partner: it is given in return for a commitment, or a commitment is given in return for it. A commitment has one partner only."
    InReturnForItself c -> "The commitment " <> text c <> " cannot be given in return for itself."
    WithinItself c -> "The commitment " <> text c <> " would be made within itself, directly or through the commitments it is made within."
    StillInUse kind u by -> "The " <> kindWords kind <> " " <> text u <> " cannot be removed: " <> text by <> " still names it. Remove or correct that item first."
    UndoesFulfilled c -> "This fact would undo the commitment " <> text c <> ", which a term created, or change who owes it, to whom or in what, while an event still fulfils it. Take that event back first."
    NotInGroup item group -> "The item " <> text item <> " is not in the group " <> text group <> " on the day this fact takes it out from: from the beginning, when it names no day. Name a day on which the item is in that group."
    NoStatus u kind -> "The item " <> text u <> " is a " <> kindWords kind <> ": only an event, a commitment or a contract can be proposed, validated, cancelled or auto."
    MarkedUnknown u -> "A status is said of the item " <> text u <> ", which is not in the journal."
    CannotCount u reason -> "The item " <> text u <> " cannot count, for the reason it could not be entered now. " <> describe reason
    FulfilsCancelled e c -> "The event " <> text e <> " fulfils the commitment " <> text c <> ", which is cancelled: it cannot count as done for it. Take that fulfilment back with unassign_event first, or validate the commitment."
    SaysAStatus -> "What this agent enters is proposed or auto: it cannot say the status of an item itself. A person validates or cancels."
    OnlyProposes -> "What this agent enters is only proposed, and this fact would change what counts at once. It may enter events, commitments, contracts, resources, agents, processes and groups, and name, figure, group or fulfil with what is still proposed; a person does the rest."
    NeedsWhatDoesNotCount c needed -> "The commitment " <> text c <> " cannot count while " <> text needed <> ", which it names as its contract, as what it is exchanged for or as what it is made within, is proposed or cancelled. Validate that one first."
    StillCounted u reason -> "The item " <> text u <> " cannot stop counting, for the reason it cannot be taken back. " <> describe reason
    UnknownAuthor a -> "This message is written by the agent " <> text a <> ", who is not in the journal."
  where
    text = UUID.toText

-- | A kind as a sentence names it: "agent", "resource type".
kindWords :: Type -> Text
kindWords =
    T.toLower . \case
        TType t -> T.pack (show t)
        HType t -> T.replace "Type" " type" (T.pack (show t))

{- | A message is accepted when its fact is, and when the agent who wrote
it, if it names one, is in the journal or is added by this very fact.
-}
checkMessage :: State -> Message -> Either Refusal ()
checkMessage s m = checkFrom s (metadata m).author (metadata m).status (payload m)

{- | The same for a fact not yet in a message: an interface checks what it is
about to send, written by the agent it speaks for.
-}
checkFrom :: State -> Maybe UUID -> Maybe Born -> Payload -> Either Refusal ()
checkFrom s author status fact = traverse_ authored author *> traverse_ entered status *> checkAmong (if status == Just Proposed then proposed s else Set.empty) s fact
  where
    -- what is entered as proposed must not change what counts, and nobody who enters with a status says one
    entered born = refuseIf (not (null [x | Marked x <- [fact]])) SaysAStatus *> refuseIf (born == Proposed && not (any waits (proposable fact) || firstName)) OnlyProposes
    -- an item is named once by whoever enters it: its first identifier of a name changes no figure
    firstName = not (null [i | AddedIdentifier i <- [fact], identifierKey i `Map.notMember` s.identifiers])
    waits u = u `Map.notMember` s.index || not (countsIn s u)
    authored a = refuseIf (not (any (Map.member a . (.agents)) [s, apply fact s])) (UnknownAuthor a)

-- | Whether a fact may enter the journal whose accepted facts make that state.
check :: State -> Payload -> Either Refusal ()
check = checkAmong Set.empty

{- | The same, with those items kept beside what counts and what the fact
names: what is entered as proposed is judged with everything that waits for
a yes, so that the payment an assistant proposes sees the delivery it
proposed just before, and what a term adds to its price.
-}
checkAmong :: Set UUID -> State -> Payload -> Either Refusal ()
checkAmong kept whole fact = case [x | Marked x <- [fact]] of
    [] -> judge (countedBut (kept <> named fact) whole) fact
    marks -> traverse_ (checkMark whole) marks

{- | A status that makes an item count is checked as the entry of that item
among what counts, with what it fulfils or what fulfils it; one that stops
it counting, as taking it back (ADR 0035).
-}
checkMark :: State -> Mark -> Either Refusal ()
checkMark s x = do
    kind <- maybe (Left (MarkedUnknown x.item)) (Right . (.kind)) (Map.lookup x.item s.index)
    removal <- maybe (Left (NoStatus x.item kind)) Right (takenBack kind x.item)
    case (countsIn s x.item, x.status) of
        (True, Cancelled) -> first (StillCounted x.item) (judge (counted s) removal)
        (False, Validated) -> do
            for_ [f.commitment | f <- Map.elems s.fulfilments, f.event == x.item, Map.lookup f.commitment s.statuses == Just (Answered Cancelled)] (Left . FulfilsCancelled x.item)
            for_ (filter (not . countsIn s) (needs s x.item)) (Left . NeedsWhatDoesNotCount x.item)
            first (CannotCount x.item) (foldM_ (\st entry -> apply entry st <$ judge st entry) (apply removal (countedBut (Set.singleton x.item) s)) (entries s x.item))
        (True, Validated) -> Right ()
        (False, Cancelled) -> Right ()

-- | The facts that entered an item and linked it to what counts: itself, then each fulfilment whose other end counts.
entries :: State -> UUID -> [Payload]
entries s u =
    [AddedEvent e | e <- toList (Map.lookup u s.events)]
        <> [AddedCommitment c | c <- toList (Map.lookup u s.commitments)]
        <> [AddedContract c | c <- toList (Map.lookup u s.contracts)]
        <> [Fulfilled f | f <- Map.elems s.fulfilments, (f.event == u && countsIn s f.commitment) || (f.commitment == u && countsIn s f.event)]

{- | The item a fact entered as proposed is about, when such a fact may be
written at all: it enters an item or a group, fulfils with an event or puts
it in a process, names an item, gives it a figure or puts it in a group. Everything
else changes what counts at once.
-}
proposable :: Payload -> [UUID]
proposable fact =
    [x.uuid | AddedEvent x <- [fact]]
        <> [x.uuid | AddedCommitment x <- [fact]]
        <> [x.uuid | AddedContract x <- [fact]]
        <> [x.uuid | AddedResource x <- [fact]]
        <> [x.uuid | AddedAgent x <- [fact]]
        <> [x.uuid | AddedProcess x <- [fact]]
        <> [x.uuid | DefinedGroup x <- [fact]]
        <> [f.event | Fulfilled f <- [fact]]
        <> [r.event | Reconciled r <- [fact]]
        <> [v.for | AddedValue v <- [fact]]
        <> [l.groupable | Grouped l <- [fact]]

-- | The same on a state where what does not count is already left out.
judge :: State -> Payload -> Either Refusal ()
judge s fact = case fact of
    InitiatedConnection _ -> accepted
    -- moved, it changes which equivalences convert what a term creates in another currency
    AddedResourceType x -> its (HType HType.ResourceType) x.uuid *> under HType.ResourceType x.parent *> movedFrom (.parent) x.parent (Map.lookup x.uuid s.resourceTypes)
    -- its equivalences leave with it, as the state drops them: no operation and no page removes one
    RemovedResourceType u -> gone (HType HType.ResourceType) u (below s u <> flowing s (HType HType.ResourceType) u <> termsNaming s (HType HType.ResourceType) u)
    -- entered again otherwise than it was, it changes what fires the terms, as a commitment type does and a contract given another type
    AddedEventType x -> its (HType HType.EventType) x.uuid *> under HType.EventType x.parent *> traverse_ (checkScope s) [x.providers, x.receivers, x.resources] *> movedFrom id x (Map.lookup x.uuid s.eventTypes)
    RemovedEventType u -> gone (HType HType.EventType) u (below s u <> [p.uuid | p <- Map.elems s.processTypes, u `Set.member` p.eventTypes])
    -- moved under another type, it changes who the terms bind: a first entry can undo nothing, and is not read against the journal
    AddedAgentType x -> its (HType HType.AgentType) x.uuid *> under HType.AgentType x.parent *> movedFrom (.parent) x.parent (Map.lookup x.uuid s.agentTypes)
    RemovedAgentType u -> gone (HType HType.AgentType) u (below s u)
    AddedCommitmentType x -> its (HType HType.CommitmentType) x.uuid *> under HType.CommitmentType x.parent *> traverse_ (checkScope s) [x.providers, x.receivers, x.flowscope] *> movedFrom id x (Map.lookup x.uuid s.commitmentTypes)
    RemovedCommitmentType u -> gone (HType HType.CommitmentType) u (below s u <> termsNaming s (HType HType.CommitmentType) u)
    -- entered again with a term less or changed, under another parent or with another reach, it does not undo a commitment
    -- a term created while an event fulfils it; a first entry and a term more can undo nothing, and are not read against the journal.
    -- Only the terms it did not have are checked: one that names a type removed since must not keep the others from being corrected
    AddedContractType x ->
        let before = Map.lookup x.uuid s.contractTypes
         in its (HType HType.ContractType) x.uuid
                *> under HType.ContractType x.parent
                *> traverse_ (checkTerm s) (filter (`notElem` foldMap (.terms) before) x.terms)
                *> movedFrom (\old -> (old.parent, old.reach, all (`elem` x.terms) old.terms)) (x.parent, x.reach, True) before
    RemovedContractType u -> gone (HType HType.ContractType) u (below s u) *> keepsCreated s fact
    AddedProcessType x -> its (HType HType.ProcessType) x.uuid *> under HType.ProcessType x.parent *> traverse_ (known s (HType HType.EventType)) x.eventTypes
    RemovedProcessType u -> gone (HType HType.ProcessType) u (below s u)
    AddedResource x -> its (TType TType.Resource) x.uuid *> known s (HType HType.ResourceType) x.type_ *> movedFrom (.type_) x.type_ (Map.lookup x.uuid s.resources)
    RemovedResource u -> gone (TType TType.Resource) u (flowing s (TType TType.Resource) u)
    -- entered again, under another type, on another day or between other agents, it can stop firing a term:
    -- the whole event is compared, which costs less than proving which of its fields no term will ever read
    AddedEvent x -> its (TType TType.Event) x.uuid *> checkEvent s x *> movedFrom id x (Map.lookup x.uuid s.events)
    -- what it fulfils and the processes it belongs to leave with it
    RemovedEvent u -> known s (TType TType.Event) u *> keepsCreated s fact
    AddedAgent x -> its (TType TType.Agent) x.uuid *> known s (HType HType.AgentType) x.type_ *> movedFrom (.type_) x.type_ (Map.lookup x.uuid s.agents)
    RemovedAgent u -> gone (TType TType.Agent) u ([m.uuid | m <- movements s, u `elem` [m.provider, m.receiver]] <> termsNaming s (TType TType.Agent) u)
    AddedCommitment x -> its (TType TType.Commitment) x.uuid *> checkCommitment s x *> movedFrom id x (Map.lookup x.uuid s.commitments)
    -- an event that fulfils it is taken back first, though the state would drop the fulfilment
    RemovedCommitment u -> keepsCreated s fact *> gone (TType TType.Commitment) u (usingCommitment s u)
    AddedContract x -> its (TType TType.Contract) x.uuid *> known s (HType HType.ContractType) x.type_ *> movedFrom (.type_) x.type_ (Map.lookup x.uuid s.contracts)
    RemovedContract u -> gone (TType TType.Contract) u (usingContract s u)
    AddedProcess x -> its (TType TType.Process) x.uuid *> known s (HType HType.ProcessType) x.type_
    -- what belongs to it is taken out of it first, though the state would drop the reconciliation
    RemovedProcess u -> gone (TType TType.Process) u [r.event | r <- Map.elems s.reconciliations, r.process == u]
    -- Identifiers, values, configurations and what is put in a group are not
    -- checked yet: an identifier given to an item that is not in the journal passes.
    AddedIdentifierType _ -> accepted
    ChangedIdentifierType _ _ -> accepted
    RemovedIdentifierType _ -> accepted
    AddedIdentifier _ -> accepted
    AddedValueType _ -> accepted
    ChangedValueType _ _ -> accepted
    RemovedValueType _ -> accepted
    AddedValue _ -> accepted
    Configured _ -> accepted
    Unconfigured _ -> accepted
    AddedGroupType x -> its (HType HType.GroupType) x.uuid *> under HType.GroupType x.parent
    RemovedGroupType u -> gone (HType HType.GroupType) u (below s u)
    DefinedGroup x -> its (TType TType.Group) x.uuid *> known s (HType HType.GroupType) x.type_ *> traverse_ (known s (TType TType.Group)) x.parent
    RemovedGroup u -> gone (TType TType.Group) u [g.uuid | g <- Map.elems s.groups, g.parent == Just u]
    Grouped _ -> accepted
    -- taken out from a day it is not in the group, an item would stay in it from the day it enters it
    Ungrouped x -> refuseIf (x.group `notElem` groupsOn (dayOf x.since) s x.groupable) (NotInGroup x.groupable x.group)
    Reconciled r -> known s (TType TType.Event) r.event *> known s (TType TType.Process) r.process
    Unreconciled _ -> accepted
    Fulfilled f -> checkFulfilment s f
    Unfulfilled _ -> keepsCreated s fact
    -- a second rate as near as the first leaves no rate to choose, and the rate of its day gone leaves none:
    -- either way a commitment a term creates in another currency is no longer created
    DefinedEquivalence e -> traverse_ (known s (HType HType.ResourceType)) [e.from, e.to] *> keepsCreated s fact
    RemovedEquivalence _ -> keepsCreated s fact
    -- a status is judged on the whole journal, before anything is left out
    Marked _ -> accepted
  where
    -- an item entered again otherwise than it was changes what the terms create: the journal is read only then
    movedFrom place to before = if any ((/= to) . place) before then keepsCreated s fact else accepted
    accepted = Right ()
    -- an identifier names one item: added under it, an item of another kind would take the place of the first in the index
    its kind u = traverse_ (Left . WrongKind kind u . (.kind)) (mfilter ((/= kind) . (.kind)) (Map.lookup u s.index))
    -- what is removed is an item of the kind the fact says: a removal under another kind would only make the item unknown
    gone kind u users = known s kind u *> unused kind u users
    under kind = traverse_ (known s (HType kind))

-- | What is taken back before a commitment: the events that fulfil it, and the commitments made within it or given in return for it.
usingCommitment :: State -> UUID -> [UUID]
usingCommitment s u = map (.event) (l.fulfilling u) <> map (.uuid) (l.madeWithin u <> l.givenFor u)
  where
    l = links s

-- | What is taken back before a contract: the commitments that name it.
usingContract :: State -> UUID -> [UUID]
usingContract s u = [c.uuid | c <- Map.elems s.commitments, c.contract == Just u]

{- | What is to be refused before that item can be: what counts and names or
fulfils what its no takes back, and what fulfils a debt a term would no
longer create. A no to what does not count is held by nothing. Given the
state once, it reads the journal once for all the items asked.
-}
holding :: State -> UUID -> [UUID]
holding s = \asked -> if countsIn s asked then heldBy asked (carriedByNo s asked) else []
  where
    now = counted s
    -- the debts something fulfils, under each item they are read from: only those can be undone by taking it back
    paid = Map.fromListWith (<>) [(u, [debt]) | debt <- createdIn now, not (null ((links now).fulfilling debt.uuid)), u <- readFrom now (links now) debt.source]
    heldBy asked taken =
        let after = foldr apply now [fact | u <- taken, entry <- toList (Map.lookup u s.index), fact <- toList (takenBack entry.kind u)]
         in nubOrd . filter (`notElem` taken) $
                concatMap (usingCommitment now) taken
                    <> [c | asked `Map.member` s.contracts, c <- usingContract now asked]
                    <> [f.event | debt <- undone after (foldMap (\u -> Map.findWithDefault [] u paid) taken), f <- (links after).fulfilling debt.uuid]

-- | The fact that takes back an item of a kind that has a status (ADR 0035): an event, a commitment or a contract.
takenBack :: Type -> UUID -> Maybe Payload
takenBack kind u = case kind of
    TType TType.Event -> Just (RemovedEvent u)
    TType TType.Commitment -> Just (RemovedCommitment u)
    TType TType.Contract -> Just (RemovedContract u)
    TType TType.Resource -> Nothing
    TType TType.Agent -> Nothing
    TType TType.Process -> Nothing
    TType TType.Group -> Nothing
    HType _ -> Nothing

-- | Refuse for that reason when what it says holds.
refuseIf :: Bool -> Refusal -> Either Refusal ()
refuseIf broken reason = if broken then Left reason else Right ()

{- | That item is in the journal, and is of that kind. The reason tells an
item of another kind from one that is not there.
-}
known :: State -> Type -> UUID -> Either Refusal ()
known s kind u = first (const reason) (Exchange.known s kind u)
  where
    reason = maybe (Unknown kind u) (WrongKind kind u . (.kind)) (Map.lookup u s.index)

-- | The item of that kind, taken from its collection.
found :: State -> Type -> Map UUID a -> UUID -> Either Refusal a
found s kind items u = known s kind u *> maybe (Left (Unknown kind u)) Right (Map.lookup u items)

-- | The items a scope names are in the journal.
checkScope :: State -> Scope -> Either Refusal ()
checkScope s = \case
    Empty -> Right ()
    Anything -> Right ()
    IsItem kind u -> known s kind u
    HasUserType kind u -> known s (HType (typeKind kind)) u
    HasType _ -> Right ()
    And a b -> checkScope s a *> checkScope s b
    Or a b -> checkScope s a *> checkScope s b
    Not a -> checkScope s a
    Identified _ -> Right ()

-- | The kind of the types that items of a kind have above them: their type, or their parent.
typeKind :: Type -> HType.Type
typeKind = \case
    HType kind -> kind
    TType TType.Resource -> HType.ResourceType
    TType TType.Event -> HType.EventType
    TType TType.Agent -> HType.AgentType
    TType TType.Commitment -> HType.CommitmentType
    TType TType.Contract -> HType.ContractType
    TType TType.Process -> HType.ProcessType
    TType TType.Group -> HType.GroupType

-- | Who gives what to whom: what an event and a commitment have in common.
data Movement = Movement
    { uuid :: UUID
    , provider :: UUID
    , receiver :: UUID
    , flow :: Flow
    }

-- | What a type lets its events or its commitments move, and between whom.
data Allowed = Allowed
    { type_ :: UUID
    , providers :: Scope
    , receivers :: Scope
    , resources :: Scope
    }

movements :: State -> [Movement]
movements s =
    [Movement{uuid = e.uuid, provider = e.provider, receiver = e.receiver, flow = e.flow} | e <- Map.elems s.events]
        <> [Movement{uuid = c.uuid, provider = c.provider, receiver = c.receiver, flow = c.flow} | c <- Map.elems s.commitments]

-- | The resource or the resource type a flow names.
flowed :: Flow -> (Type, UUID)
flowed = \case
    ResourceFlow resource -> (TType TType.Resource, resource.uuid)
    ResourceTypeFlow resourceType -> (HType HType.ResourceType, resourceType.uuid)

-- | The agents and what flows are in the journal, and within what the type allows.
checkMovement :: State -> Allowed -> Movement -> Either Refusal ()
checkMovement s allowed m = do
    known s agent m.provider
    known s agent m.receiver
    known s kind item
    refuseIf (not (member s agent m.provider allowed.providers)) (ProviderOutOfScope m.provider allowed.type_)
    refuseIf (not (member s agent m.receiver allowed.receivers)) (ReceiverOutOfScope m.receiver allowed.type_)
    refuseIf (not (member s kind item allowed.resources)) (ResourceOutOfScope item allowed.type_)
  where
    agent = TType TType.Agent
    (kind, item) = flowed m.flow

checkEvent :: State -> Event -> Either Refusal ()
checkEvent s e = do
    t <- found s (HType HType.EventType) s.eventTypes e.type_
    -- an event whose type makes it create its resource is entered before that resource
    present <- if t.createResource then creating s e.flow else Right s
    checkMovement
        present
        Allowed{type_ = t.uuid, providers = t.providers, receivers = t.receivers, resources = t.resources}
        Movement{uuid = e.uuid, provider = e.provider, receiver = e.receiver, flow = e.flow}
    -- an event entered again still fulfils what it fulfilled: with what those commitments promise
    for_ (l.fulfilledBy e.uuid) $ \f -> traverse_ (inKind present f.commitment e.flow) (promised f.commitment)
  where
    l = links s
    -- a commitment of the journal promises what its flow names, one a term created the resource type it is owed in
    promised c = (whatFlows . (.flow) <$> Map.lookup c s.commitments) <|> ((.resourceType) <$> find ((== c) . (.uuid)) (snd (outcomes s l)).created)

-- | The state once the resource of a flow is entered, its type being in the journal.
creating :: State -> Flow -> Either Refusal State
creating s = \case
    ResourceFlow resource -> apply (AddedResource resource) s <$ known s (HType HType.ResourceType) resource.type_
    ResourceTypeFlow _ -> Right s

checkCommitment :: State -> Commitment -> Either Refusal ()
checkCommitment s c = do
    t <- found s (HType HType.CommitmentType) s.commitmentTypes c.type_
    checkMovement
        s
        Allowed{type_ = t.uuid, providers = t.providers, receivers = t.receivers, resources = t.flowscope}
        Movement{uuid = c.uuid, provider = c.provider, receiver = c.receiver, flow = c.flow}
    traverse_ (known s (TType TType.Contract)) c.contract
    traverse_ paired c.inReturnFor
    traverse_ called c.within
    -- a commitment entered again is still fulfilled by the same events: with what it now promises
    for_ (l.fulfilling c.uuid) $ \f -> traverse_ (\e -> inKind s c.uuid e.flow (whatFlows c.flow)) (Map.lookup f.event s.events)
  where
    -- a commitment entered again takes the place of its former self, so its links are read once it is in
    after = apply (AddedCommitment c) s
    l = links after
    commitment = TType TType.Commitment
    paired other = do
        refuseIf (other == c.uuid) (InReturnForItself c.uuid)
        known s commitment other
        traverse_ (Left . AlreadyPaired) (find ((/= 1) . length . partners) [other, c.uuid])
    -- a pair is one whether it is said on one side or on both
    partners u = nubOrd (foldMap (maybeToList . (.inReturnFor)) (Map.lookup u after.commitments) <> map (.uuid) (l.givenFor u))
    called broader = do
        refuseIf (c.uuid `elem` broaderThan after c.uuid) (WithinItself c.uuid)
        known s commitment broader
        volume <- first Uncomputable (lookupCommitment after broader >>= followUp after l)
        refuseIf (volume.called > volume.promise) (CalledBeyondPromise broader (volume.called - volume.promise))

{- | The commitments a commitment is made within, the nearest first. One met
a second time ends the walk.
-}
broaderThan :: State -> UUID -> [UUID]
broaderThan s = go Set.empty
  where
    go seen u = do
        above <- filter (`Set.notMember` seen) (maybeToList (Map.lookup u s.commitments >>= (.within)))
        above : go (Set.insert above seen) above

{- | What fulfils a commitment never adds up to more than it promises. An
entered commitment promises its quantity and what terms add to its price,
less what the commitments made within it promise in its place, as the
schedule counts it. A commitment created by a term promises its amount.
-}

{- | An event fulfils a commitment with what it promises: that very resource
or, when a type is promised, a thing of that type or of a type under it. A
count of francs is no count of euros, whatever the quantity. What the event
moves is read from the journal, not from the copy its flow carries.
-}
inKind :: State -> UUID -> Flow -> UUID -> Either Refusal ()
inKind s commitment flow promised = refuseIf (not (isAscendantOf s moved promised)) (FulfilledInAnotherKind commitment moved promised)
  where
    moved = whatFlows flow

-- | The resource or the resource type a flow names.
whatFlows :: Flow -> UUID
whatFlows = snd . flowed

checkFulfilment :: State -> Fulfilment -> Either Refusal ()
checkFulfilment s f = do
    e <- found s (TType TType.Event) s.events f.event
    done <- first Uncomputable (fulfilledOf after l f.commitment)
    (promised, promise, doubts) <- promiseOf after l f.commitment
    inKind s f.commitment e.flow promised
    refuseIf (done > promise) $ case doubts of
        [] -> FulfilledBeyondPromise f.commitment (done - promise)
        doubt : _ -> FulfilledBeyondKnownPromise f.commitment (done - promise) doubt
  where
    after = apply (Fulfilled f) s
    l = links after

{- | What a commitment can be fulfilled for in all: the thing it promises,
how much of it once what is called on it is taken off and what terms add to
its price is counted, and what leaves that price in doubt.
-}
promiseOf :: State -> Links -> UUID -> Either Refusal (UUID, Rational, [Problem])
promiseOf s l u = case Map.lookup u s.commitments of
    Just c -> do
        follow <- first Uncomputable (followUp s l c)
        -- a happening that could not be read may be one whose terms add to this price
        pure (whatFlows c.flow, follow.promise - follow.called + addedTo s l c, unread)
    Nothing -> maybe (Left (Unknown (TType TType.Commitment) u)) (\created -> Right (created.resourceType, created.amount, [])) (find ((== u) . (.uuid)) outcome.created)
  where
    -- the terms of the whole journal: read for a commitment a term created, for the doubt of a refusal, and by whoever asks what is left
    (unread, outcome) = outcomesWithDoubts s l

{- | How much more a commitment can be fulfilled for before a fulfilment is
refused as beyond its promise: what 'check' allows, for whoever wants to
fulfil it for all that fits. Offered more than that, it takes that much, or
refuses when its price is in doubt: a term that could not be computed may
add to it, and what does not fit may be owed after all.
-}
room :: State -> UUID -> Rational -> Either Refusal Rational
room s u offered = do
    (_, promise, doubts) <- promiseOf s l u
    done <- first Uncomputable (fulfilledOf s l u)
    let left = promise - done
    if offered <= left
        then Right offered
        else case doubts of
            [] -> Right left
            doubt : _ -> Left (FulfilledBeyondKnownPromise u (offered - left) doubt)
  where
    l = links s

{- | What is left to fulfil of a commitment, entered or created by a term:
what pays it off in full. Not known while a term that could not be computed
may add to its promise.
-}
leftOf :: State -> UUID -> Either Refusal Rational
leftOf s u = do
    (_, promise, doubts) <- promiseOf s l u
    done <- first Uncomputable (fulfilledOf s l u)
    maybe (Right (promise - done)) (Left . LeftInDoubt u) (listToMaybe doubts)
  where
    l = links s

{- | A fact does not undo a commitment a term created while an event
fulfils it, nor make of it another debt: that event has to be taken back
first (ADR 0023).
-}
keepsCreated :: State -> Payload -> Either Refusal ()
keepsCreated s fact = traverse_ (Left . UndoesFulfilled . (.uuid)) (listToMaybe (undone (apply fact s) (createdIn s)))

-- | The commitments the terms create in a journal.
createdIn :: State -> [Created]
createdIn s = (snd (outcomes s (links s))).created

{- | Those commitments, created by a term, that a journal no longer creates
while something in it still fulfils them.
-}
undone :: State -> [Created] -> [Created]
undone after = filter (\c -> not (null (l.fulfilling c.uuid)) && owed c `notElem` map owed (createdFrom after l c.source))
  where
    l = links after
    -- who owes what to whom: were it another debt under the same identifier, the events that fulfil it would settle that one
    owed c = (c.uuid, c.resourceType, c.provider, c.receiver)

-- | What a term names is in the journal: the items of the scope that fires it, and what its commitments will name.
checkTerm :: State -> Term -> Either Refusal ()
checkTerm s t = do
    checkScope s $ case t.trigger of
        WhenCommitted scope -> scope
        WhenFulfilled scope -> scope
    traverse_ (uncurry (known s)) (namedBy t)
    case t.effect of
        AddsToPrice _ -> Right ()
        Schedules _ -> Right ()
        Creates creation -> checkScope s creation.among

{- | What the commitments a term creates will name: their type, the parties
it names, and the resource type they are promised in when it says one.
-}
namedBy :: Term -> [(Type, UUID)]
namedBy t = case t.effect of
    AddsToPrice _ -> []
    Schedules _ -> []
    Creates creation ->
        (HType HType.CommitmentType, creation.type_)
            : concatMap party [creation.provider, creation.receiver]
                <> [(HType HType.ResourceType, u) | u <- maybeToList creation.expressedIn]
  where
    party = \case
        TriggerProvider -> []
        TriggerReceiver -> []
        Named agent -> [(TType TType.Agent, agent)]

-- | The terms whose commitments will name that item.
termsNaming :: State -> Type -> UUID -> [UUID]
termsNaming s kind u = [t.uuid | contractType <- Map.elems s.contractTypes, t <- contractType.terms, (kind, u) `elem` namedBy t]

-- | An item is removed only once nothing names it: the first item that still does refuses it.
unused :: Type -> UUID -> [UUID] -> Either Refusal ()
unused kind u = traverse_ (Left . StillInUse kind u) . listToMaybe

-- | The items of a type and the types it is the parent of.
below :: State -> UUID -> [UUID]
below s u = [item | (item, entry) <- Map.toList s.index, item /= u, entry.above == Just u]

-- | The events and the commitments whose flow names that resource or that resource type.
flowing :: State -> Type -> UUID -> [UUID]
flowing s kind u = [m.uuid | m <- movements s, flowed m.flow == (kind, u)]
