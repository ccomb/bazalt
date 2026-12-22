{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE StrictData #-}

{- | The REA state and the keys of its collections. It lives apart from
"Rea.State" so that the scope and ancestry questions, which the fold of
the journal itself asks, can be written over a 'State'.
-}
module Rea.State.Types (
    State (..),
    Entry (..),
    Entered (..),
    FieldKey (..),
    ValueKey (..),
    TypeKey (..),
    ScopeKey (..),
    ConfigKey (..),
    LinkKey (..),
    Standing (..),
    ReconciliationKey (..),
    FulfilmentKey (..),
    Backward (..),
    EquivalenceKey (..),
    empty,
    identifierKey,
    valueKey,
    identifierTypeKey,
    valueTypeKey,
    configKey,
    linkKey,
    reconciliationKey,
    fulfilmentKey,
    equivalenceKey,
    scopeKey,
) where

import Agent.Agent (Agent)
import AgentType.AgentType (AgentType)
import Commitment.Commitment (Commitment)
import Commitment.Fulfilment qualified as Fulfilment
import CommitmentType.CommitmentType (CommitmentType)
import Configuration (Configuration (..))
import Configuration.Table qualified as Table (Table (..))
import Configuration.Zone (Zone)
import Contract.Contract (Contract)
import ContractType.ContractType (ContractType)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Ord (comparing)
import Data.Set (Set)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Clock.POSIX (POSIXTime)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Event.Event (Event)
import EventType.EventType (EventType)
import Group.Group (Group)
import Group.Link qualified as GroupLink
import GroupType.GroupType (GroupType)
import Hierarchy.Type qualified as HType
import Ident.Identifier qualified as Identifier
import Ident.IdentifierType qualified as IdentifierType
import Process.Process (Process)
import Process.Reconcile qualified as Reconcile
import ProcessType.ProcessType (ProcessType)
import Resource.Resource (Resource)
import ResourceType.Equivalence qualified as Equivalence
import ResourceType.ResourceType (ResourceType)
import Scope (Scope (..))
import Status (Status)
import Type (Type (..))
import Value.Value qualified as Value
import Value.ValueType qualified as ValueType

{- | Everything the facts in force say. The studio holds the same
(@State.elm@), less the fulfilments and the equivalences, which it does not
show yet, and less the links read backwards, which only the checks and the
views of this library need. It keeps the latest value of each name only, and applies each
group link as it arrives, whatever the day it holds from.
-}
data State = State
    { resources :: Map UUID Resource
    , events :: Map UUID Event
    , agents :: Map UUID Agent
    , commitments :: Map UUID Commitment
    , contracts :: Map UUID Contract
    , processes :: Map UUID Process
    , groups :: Map UUID Group
    , resourceTypes :: Map UUID ResourceType
    , eventTypes :: Map UUID EventType
    , agentTypes :: Map UUID AgentType
    , commitmentTypes :: Map UUID CommitmentType
    , contractTypes :: Map UUID ContractType
    , processTypes :: Map UUID ProcessType
    , groupTypes :: Map UUID GroupType
    , index :: Map UUID Entry
    -- ^ the kind of every item and what is above it
    , identifierTypes :: Map TypeKey IdentifierType.IdentifierType
    , identifiers :: Map FieldKey Identifier.Identifier
    , valueTypes :: Map TypeKey ValueType.ValueType
    , values :: Map ValueKey Value.Value
    , configs :: Map ConfigKey Configuration
    , grouped :: Map LinkKey Standing
    , reconciliations :: Map ReconciliationKey Reconcile.Reconciliation
    , fulfilments :: Map FulfilmentKey Fulfilment.Fulfilment
    , equivalences :: Map EquivalenceKey Equivalence.Equivalence
    , statuses :: Map UUID Status
    -- ^ the status of the items a fact gave one to (ADR 0035); an item that is not here counts
    , entered :: Map UUID Entered
    -- ^ who last wrote the items a message gave a status to, and when
    , backward :: Backward
    -- ^ what the commitments and the fulfilments above say, read from the other end
    }
    deriving (Eq, Show)

{- | The links of the commitments and of the fulfilments, read backwards:
from a commitment to those that name it, from an event to what it fulfils.
They say nothing the facts do not say: they are kept as each fact arrives so
that checking a fact entered does not read the whole journal. Each holds
identifiers only, in their order, whatever the order the facts came in.
-}
data Backward = Backward
    { givenFor :: Map UUID (Set UUID)
    -- ^ The commitments that say they are given in return for this one.
    , madeWithin :: Map UUID (Set UUID)
    -- ^ The commitments made within this one: the calls on a volume.
    , fulfilling :: Map UUID (Set UUID)
    -- ^ The events that fulfil this commitment, entered or created by a term.
    , fulfilledBy :: Map UUID (Set UUID)
    -- ^ The commitments this event fulfils.
    }
    deriving (Eq, Show)

{- | What the state knows of an item whatever its kind: that kind, and what
is above it, which is the type of an entity and the parent of a type.
-}
data Entry = Entry {kind :: Type, above :: Maybe UUID}
    deriving (Eq, Show)

{- | Who last wrote an item by a message that gave it a status, when the
interface knew it, and when: what a person who checks it asks first.
-}
data Entered = Entered {by :: Maybe UUID, at :: POSIXTime}
    deriving (Eq, Show)

{- | What tells two identifiers apart, and the values of two names: the item
they are for and their name. They come in the studio's order, by the name of the
kind first: names are shown in that order, and it says which of two
identifiers stays when a renaming makes them one.
-}
data FieldKey = FieldKey Type UUID Text
    deriving (Eq, Show)

instance Ord FieldKey where
    compare = comparing (\(FieldKey t u name) -> (kindName t, u, name))

{- | What tells two values apart: the item and the name, then the instant
the value holds from. Those of one name on one item come oldest first.
-}
data ValueKey = ValueKey FieldKey POSIXTime
    deriving (Eq, Ord, Show)

{- | What tells two identifier types apart, and two value types. They come
in the studio's order, the one of the scope and the name written as one
text: it says which of two types of the same name gives an item its blank
identifier.
-}
data TypeKey = TypeKey ScopeKey Text
    deriving (Eq, Show)

instance Ord TypeKey where
    compare = comparing (\(TypeKey (ScopeKey scope) name) -> scope <> "/" <> name)

{- | A scope as the studio names it to tell two scopes apart. That name
does not say what an 'Identified' scope identifies, so all of them are one.
-}
newtype ScopeKey = ScopeKey Text
    deriving (Eq, Ord, Show)

{- | What tells two configurations apart. They come in the studio's order,
the one of the key written as one text: menus first, then the tables, then the
zones by their name.
-}
data ConfigKey
    = ZoneKey Zone ScopeKey
    | MenuKey HType.Type UUID
    | TableKey UUID
    deriving (Eq, Show)

instance Ord ConfigKey where
    compare = comparing $ \case
        ZoneKey zone (ScopeKey scope) -> "ZoneDisplay/" <> shown zone <> "/" <> scope
        MenuKey what u -> "MenuDisplay/" <> shown what <> "/" <> UUID.toText u
        TableKey u -> "TableDisplay/" <> UUID.toText u

{- | What tells two group links apart: the item, then the group, then the
instant the link holds from. The kind of the item is not part of it. The
links of one item come together, those of one group oldest first.
-}
data LinkKey = LinkKey UUID UUID POSIXTime
    deriving (Eq, Ord, Show)

-- | What a group link says of an item from its instant on: in the group, or out of it.
data Standing = In | Out
    deriving (Eq, Show)

{- | What tells two reconciliations apart: the event, then the process.
The quantity is not part of it.
-}
data ReconciliationKey = ReconciliationKey UUID UUID
    deriving (Eq, Ord, Show)

{- | What tells two fulfilments apart: the event, then the commitment. The
quantity is not part of it: fulfilling again replaces.
-}
data FulfilmentKey = FulfilmentKey UUID UUID
    deriving (Eq, Ord, Show)

-- | What tells two equivalences apart: the two resource types, then the date it holds from.
data EquivalenceKey = EquivalenceKey UUID UUID POSIXTime
    deriving (Eq, Ord, Show)

empty :: State
empty =
    State
        { resources = Map.empty
        , events = Map.empty
        , agents = Map.empty
        , commitments = Map.empty
        , contracts = Map.empty
        , processes = Map.empty
        , groups = Map.empty
        , resourceTypes = Map.empty
        , eventTypes = Map.empty
        , agentTypes = Map.empty
        , commitmentTypes = Map.empty
        , contractTypes = Map.empty
        , processTypes = Map.empty
        , groupTypes = Map.empty
        , index = Map.empty
        , identifierTypes = Map.empty
        , identifiers = Map.empty
        , valueTypes = Map.empty
        , values = Map.empty
        , configs = Map.empty
        , grouped = Map.empty
        , reconciliations = Map.empty
        , fulfilments = Map.empty
        , equivalences = Map.empty
        , statuses = Map.empty
        , entered = Map.empty
        , backward = Backward Map.empty Map.empty Map.empty Map.empty
        }

identifierKey :: Identifier.Identifier -> FieldKey
identifierKey i = FieldKey i.what i.for i.name

valueKey :: Value.Value -> ValueKey
valueKey v = ValueKey (FieldKey v.what v.for v.name) v.since

identifierTypeKey :: IdentifierType.IdentifierType -> TypeKey
identifierTypeKey it = TypeKey (scopeKey it.scope) it.name

valueTypeKey :: ValueType.ValueType -> TypeKey
valueTypeKey vt = TypeKey (scopeKey vt.scope) vt.name

configKey :: Configuration -> ConfigKey
configKey = \case
    ZoneDisplay zone _ scope -> ZoneKey zone (scopeKey scope)
    MenuDisplay what uuid _ -> MenuKey what uuid
    TableDisplay table -> TableKey table.uuid

linkKey :: GroupLink.Link -> LinkKey
linkKey l = LinkKey l.groupable l.group l.since

reconciliationKey :: Reconcile.Reconciliation -> ReconciliationKey
reconciliationKey r = ReconciliationKey r.event r.process

fulfilmentKey :: Fulfilment.Fulfilment -> FulfilmentKey
fulfilmentKey f = FulfilmentKey f.event f.commitment

equivalenceKey :: Equivalence.Equivalence -> EquivalenceKey
equivalenceKey e = EquivalenceKey e.from e.to e.since

-- | The port of @Scope.toString@.
scopeKey :: Scope -> ScopeKey
scopeKey = ScopeKey . name
  where
    name = \case
        Empty -> "Nothing"
        Anything -> "Anything"
        IsItem t u -> kindName t <> "(uuid=" <> UUID.toText u <> ")"
        HasType t -> kindName t
        HasUserType t u -> kindName t <> "(typeUuid=" <> UUID.toText u <> ")"
        Identified _ -> "Identified"
        And a b -> "(" <> name a <> ") And (" <> name b <> ")"
        Or a b -> "(" <> name a <> ") Or (" <> name b <> ")"
        Not a -> "Not (" <> name a <> ")"

-- | The name of a kind in the studio (@Type.toString@): the spelling of its constructor.
kindName :: Type -> Text
kindName = \case
    TType t -> shown t
    HType t -> shown t

-- | A constructor as it is spelled, which is how the studio names kinds and zones.
shown :: (Show a) => a -> Text
shown = T.pack . show
