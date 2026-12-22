{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | What Bazalt can be asked: its operations over the REA state. Each is one
value; listing it in 'catalogue' is all it takes to serve it.
-}
module Gateway.Catalogue (
    catalogue,
    ruled,
) where

import Configuration.Zone (Zone (SmallcardZone))
import ContractType.ContractType qualified as ContractType
import Data.Aeson (FromJSON, Object, ToJSON, Value (..), parseJSON, toJSON)
import Data.Aeson.Types (parseEither, parseMaybe)
import Data.Bifunctor (first)
import Data.Map.Strict qualified as Map
import Data.Maybe (mapMaybe)
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as T
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import GHC.Generics (Generic)
import Gateway.Catalogue.Common (Kind, kindType)
import Gateway.Catalogue.Configure (configuring)
import Gateway.Catalogue.Group (grouping)
import Gateway.Catalogue.Number (Numbered, numberingOperations, numbersOf)
import Gateway.Catalogue.Record (recording)
import Gateway.Catalogue.Status (marking)
import Gateway.Catalogue.Table (tabling)
import Gateway.Catalogue.View (viewing)
import Gateway.Operation (About (..), Closed (..), Context (..), Operation, Refusal (..), Registry, RegistryError, ToSchema, callerEnters, callerId, command, deciding, query, reading, registry)
import Payload (Payload)
import Rea.Name (display)
import Rea.Rules qualified as Rules
import Rea.State (Entered (..), Entry (..), State (..), applyAs)
import Rea.Status (counted, countedBut, proposed)
import Status (Born (Proposed))

{- | What a fact written by who asks would make of the journal, or why the
rules refuse it. The gateway checks every fact of a command with it before it
sends the first one, each against what the ones before it make: a command the
rules would refuse is refused whole, and writes nothing.
-}
ruled :: Context -> State -> Payload -> Either Text State
ruled context s fact = applyAs (Entered (callerId <$> context.caller) context.arrivedAt) born fact s <$ first Rules.describe (Rules.checkFrom s (callerId <$> context.caller) born fact)
  where
    born = callerEnters =<< context.caller

{- | Every operation of Bazalt. A query reads what counts, and a command
decides on what counts and what its input names, as the rules judge a fact
(ADR 0035); the operations of the statuses themselves read everything, and
so does a table, which leaves out what does not count unless it says it
shows what waits.
-}
catalogue :: Either RegistryError (Registry State)
catalogue = registry (map (reading counted . deciding among) ([listItems] <> configuring <> grouping <> numberingOperations <> recording <> viewing <> [writeFacts]) <> map (deciding among) tabling <> marking)

{- | What a command decides on: what counts, what its input names and, for
an agent whose entries are proposed, everything that waits for a yes.
-}
among :: Context -> Value -> State -> State
among context input s = countedBut (identifiersIn input <> (if (callerEnters =<< context.caller) == Just Proposed then proposed s else Set.empty)) s

-- | Every identifier an input holds: the items it names.
identifiersIn :: Value -> Set UUID
identifiersIn = \case
    String text -> foldMap Set.singleton (UUID.fromText text)
    Object fields -> foldMap identifiersIn fields
    Array items -> foldMap identifiersIn items
    Number _ -> Set.empty
    Bool _ -> Set.empty
    Null -> Set.empty

newtype ListItems = ListItems {kind :: Kind}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed ListItems

data Item = Item
    { id :: UUID
    , name :: Text
    , above :: Maybe UUID
    , numbers :: Maybe [Numbered]
    , terms :: Maybe [Object]
    , rule :: Maybe Object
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
                \An item no display is configured for is named by its identifier. \
                \\"numbers\" gives the numbers the item was given by number_item, each with the name of its numbering; it is absent for an item with none. \
                \\"terms\" gives the terms of a contract type as the journal stores them, each with its identifier (\"uuid\"), which remove_term, end_term and \"replaces\" take; \
                \there \"since\" and \"ended\" are instants, and \"ended\" is the first instant the term no longer holds, the day after the last day given; \
                \it is absent for a contract type with none and for every other kind. \
                \\"rule\" gives a commitment type as the journal stores it: who may give (\"providers\"), who may receive (\"receivers\"), \
                \what may be exchanged (\"flowscope\") and the quantity it computes (\"qty\"), rounding included. Read it before saying the type again \
                \with \"replaces\" in add_commitment_type; it is absent for every other kind."
            }
        ( \_ state ListItems{kind} ->
            Right . Items $
                [ Item{id = uuid, name = display state SmallcardZone (kindType kind) uuid, above = entry.above, numbers = given (numbersOf state (kindType kind) uuid), terms = given (termsOf state uuid), rule = parseMaybe parseJSON . toJSON =<< Map.lookup uuid state.commitmentTypes}
                | (uuid, entry) <- Map.toList state.index
                , entry.kind == kindType kind
                ]
        )

-- | The terms of a contract type, as the journal stores them.
termsOf :: State -> UUID -> [Object]
termsOf state = maybe [] (mapMaybe (parseMaybe parseJSON . toJSON) . ContractType.terms) . (`Map.lookup` state.contractTypes)

-- | What an item has of something, or nothing to say when it has none.
given :: [a] -> Maybe [a]
given said = if null said then Nothing else Just said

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
