{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | What Bazalt can be asked: its operations over the REA state. Each is one
value; listing it in 'catalogue' is all it takes to serve it.
-}
module Gateway.Catalogue (
    catalogue,
    Kind (..),
) where

import Configuration.Zone (Zone (SmallcardZone))
import Data.Aeson (FromJSON, Object, ToJSON, Value (Object), parseJSON)
import Data.Aeson.Types (parseEither)
import Data.Bifunctor (first)
import Data.Map.Strict qualified as Map
import Data.Text (Text)
import Data.Text qualified as T
import Data.UUID (UUID)
import GHC.Generics (Generic)
import Gateway.Operation (About (..), Closed (..), Operation, Refusal (..), Registry, RegistryError, ToSchema, command, query, registry)
import Hierarchy.Type qualified as HType
import Rea.Name (display)
import Rea.State (Entry (..), State (..))
import Type (Type (..))
import Typed.Type qualified as TType

-- | Every operation of Bazalt.
catalogue :: Either RegistryError (Registry State)
catalogue = registry [listItems, writeFacts]

-- | The kinds of items the state holds: the seven REA entities and their types.
data Kind
    = Resource
    | Event
    | Agent
    | Commitment
    | Contract
    | Process
    | Group
    | ResourceType
    | EventType
    | AgentType
    | CommitmentType
    | ContractType
    | ProcessType
    | GroupType
    deriving stock (Generic, Eq, Show)
    deriving (FromJSON, ToJSON, ToSchema) via Closed Kind

kindType :: Kind -> Type
kindType kind = case kind of
    Resource -> TType TType.Resource
    Event -> TType TType.Event
    Agent -> TType TType.Agent
    Commitment -> TType TType.Commitment
    Contract -> TType TType.Contract
    Process -> TType TType.Process
    Group -> TType TType.Group
    ResourceType -> HType HType.ResourceType
    EventType -> HType HType.EventType
    AgentType -> HType HType.AgentType
    CommitmentType -> HType HType.CommitmentType
    ContractType -> HType HType.ContractType
    ProcessType -> HType HType.ProcessType
    GroupType -> HType HType.GroupType

newtype ListItems = ListItems {kind :: Kind}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed ListItems

data Item = Item
    { id :: UUID
    , name :: Text
    , above :: Maybe UUID
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed Item

newtype Items = Items {items :: [Item]}
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed Items

listItems :: Operation State
listItems =
    query
        About
            { name = "list_items"
            , title = "List the items of a kind"
            , description =
                "List every item of one kind, entity or type, with its identifier and the name the configuration gives it. \
                \\"above\" is the type of an entity, or the parent of a type; it is absent for a type with no parent. \
                \An item no display is configured for is named by its identifier."
            }
        ( \_ state ListItems{kind} ->
            Right . Items $
                [ Item{id = uuid, name = display state SmallcardZone (kindType kind) uuid, above = entry.above}
                | (uuid, entry) <- Map.toList state.index
                , entry.kind == kindType kind
                ]
        )

newtype WriteFacts = WriteFacts {facts :: [Object]}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed WriteFacts

writeFacts :: Operation State
writeFacts =
    command
        About
            { name = "write_facts"
            , title = "Write facts as they are stored"
            , description =
                "Write facts to the journal in the form the journal stores them: each is an object {\"what\": the kind of fact, \"load\": its content}. \
                \This is the low-level door, for what no other operation covers: prefer the operation made for the fact when there is one. \
                \The facts are written in the order given, and nothing is written after one the engine refuses."
            }
        (\_ _ WriteFacts{facts} -> traverse (first (InvalidInput . T.pack) . parseEither parseJSON . Object) facts)
