{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The name of an item as the configuration asks to show it: the port of
the studio's @displayZone@ (@Configuration/Zone/View.elm@).
-}
module Rea.Name (
    configured,
    display,
    identifiersOf,
    named,
    render,
) where

import Commitment.Commitment qualified as Commitment
import Configuration (Configuration (..))
import Configuration.Zone (Zone (..))
import Configuration.Zone.Fragment qualified as Zone
import Control.Applicative (asum, (<|>))
import Data.Map.Strict qualified as Map
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as T
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Event.Event qualified as Event
import Flow (Flow (..))
import Hierarchy.Type qualified as HType
import Ident.Fragment qualified as Ident
import Ident.Identifier (Identifier (..))
import Ident.IdentifierType qualified as IdentifierType
import Process.Reconcile qualified as Reconcile
import Rea.Calendar (dayOf)
import Rea.Eval (decimal, describe, eval, everyKind, fraction)
import Rea.Hierarchy (groupsOf, lineage, parentOf)
import Rea.Scope (member)
import Rea.State (ConfigKey (..), FieldKey (..), State (..), identifierKey, scopeKey)
import Resource.Resource qualified as Resource
import ResourceType.ResourceType qualified as ResourceType
import Scope (Scope (..))
import Type (Type (..))
import Typed.Type qualified as TType

{- | The name of an item in a zone: the fragments of the most specific
display configured for it, or its uuid when none is or when it gives nothing.
A zone with no display takes the one of the zone it falls back on.
-}
display :: State -> Zone -> Type -> UUID -> Text
display s zone = go Set.empty
  where
    -- the items whose name is being built: one that needs its own name, like a group that is its own ancestor, ends as a uuid
    go :: Set (Type, UUID) -> Type -> UUID -> Text
    go naming t u
        | (t, u) `Set.member` naming = UUID.toText u
        | otherwise = maybe (UUID.toText u) (orUuid u . T.concat . map (fragment (Set.insert (t, u) naming) t u)) (configured s zone t u <|> (orElse zone >>= \z -> configured s z t u))
    -- a display that gives nothing for an item, like the name of one that has none, leaves its uuid: a blank would say nothing of which item it is
    orUuid u text = if T.null text then UUID.toText u else text
    fragment naming t u = \case
        Zone.IdentifierName name -> named s name [u]
        Zone.GroupIdentifierName _ name -> named s name (groupsOf s u)
        Zone.Parent -> maybe "" (go naming (TType TType.Group)) (parentOf s u)
        Zone.Fixed string -> string
        Zone.Quantity -> case subject s t u of
            OfCommitment c -> maybe gap (\x -> either describe fraction (eval s (dayOf x.agreed) u x.qty)) c
            OfEvent _ -> ""
            OfProcess -> ""
            OfOther -> ""
        Zone.Flow -> exchanged (\(f, _, _) -> flow f)
        Zone.Provider -> exchanged (\(_, p, _) -> agent p)
        Zone.Receiver -> exchanged (\(_, _, r) -> agent r)
        Zone.EventList qtySep eventSep -> case subject s t u of
            OfProcess -> orEmpty (T.intercalate eventSep [decimal r.qty <> qtySep <> go naming (TType TType.Event) r.event | r <- Map.elems s.reconciliations, r.process == u])
            OfCommitment _ -> ""
            OfEvent _ -> ""
            OfOther -> ""
      where
        -- a commitment or an event the state does not hold shows as its uuid, like an item without a display, so that the gap is seen
        gap = UUID.toText u
        exchanged part = case subject s t u of
            OfCommitment c -> maybe gap (\x -> part (x.flow, x.provider, x.receiver)) c
            OfEvent e -> maybe gap (\x -> part (x.flow, x.provider, x.receiver)) e
            OfProcess -> ""
            OfOther -> ""
        agent = go naming (TType TType.Agent)
        flow = \case
            ResourceFlow r -> go naming (TType TType.Resource) r.uuid
            ResourceTypeFlow rt -> go naming (HType HType.ResourceType) rt.uuid
    orEmpty text = if T.null text then "(empty)" else text

{- | What a fragment can read from an item besides its identifiers. A
commitment or an event is @Nothing@ when the state does not hold it.
-}
data Subject
    = OfCommitment (Maybe Commitment.Commitment)
    | OfEvent (Maybe Event.Event)
    | OfProcess
    | OfOther

subject :: State -> Type -> UUID -> Subject
subject s t u = case t of
    TType tt -> case tt of
        TType.Commitment -> OfCommitment (Map.lookup u s.commitments)
        TType.Event -> OfEvent (Map.lookup u s.events)
        TType.Process -> OfProcess
        TType.Resource -> OfOther
        TType.Agent -> OfOther
        TType.Contract -> OfOther
        TType.Group -> OfOther
    HType ht -> case ht of
        HType.ResourceType -> OfOther
        HType.EventType -> OfOther
        HType.AgentType -> OfOther
        HType.CommitmentType -> OfOther
        HType.ContractType -> OfOther
        HType.ProcessType -> OfOther
        HType.GroupType -> OfOther

-- | The zone whose display serves when none is configured for this one.
orElse :: Zone -> Maybe Zone
orElse = \case
    SmallcardZone -> Nothing
    MenuZone -> Just SmallcardZone

{- | The fragments of the most specific display configured for an item: its
own, else the one of its type, of a parent of that type, of its kind, and at
last the one configured for anything (@Configuration.getMostSpecific@).
-}
configured :: State -> Zone -> Type -> UUID -> Maybe [Zone.Fragment]
configured s zone t u = asum (map fragmentsFor scopes)
  where
    scopes = IsItem t u : map (HasUserType t) (drop 1 (lineage s u)) <> [HasType t, Anything]
    fragmentsFor scope = Map.lookup (ZoneKey zone (scopeKey scope)) s.configs >>= matching scope
    matching scope = \case
        ZoneDisplay _ fragments scope' | scope' == scope -> Just fragments
        ZoneDisplay{} -> Nothing
        MenuDisplay{} -> Nothing
        TableDisplay{} -> Nothing

{- | The identifiers of that name borne by the items, shown one after the
other, in the order the state keeps them. Each is looked up by its key: a view
names thousands of items, and reading every identifier for each of them made
its time grow with the square of the journal.
-}
named :: State -> Text -> [UUID] -> Text
named s name us = T.intercalate ", " (map render (Map.elems (Map.restrictKeys s.identifiers keys)))
  where
    keys = Set.fromList [FieldKey what u name | what <- everyKind, u <- us]

{- | The identifiers of an item: those written for it, and a blank one for
each identifier type whose scope the item is in and that has none yet
(@Ident.Identifiable.getIdentifiers@ for an item that exists).
-}
identifiersOf :: State -> Type -> UUID -> [Identifier]
identifiersOf s t u = Map.elems (written `Map.union` blank)
  where
    written = Map.filter ((== u) . (.for)) s.identifiers
    blank = Map.fromList [(identifierKey i, i) | it <- Map.elems s.identifierTypes, member s t u it.scope, let i = Identifier t u it.name it.fragments]

-- | An identifier as text: its fragments one after the other (@Identifier.toValue@).
render :: Identifier -> Text
render = T.concat . map piece . (.fragments)
  where
    piece = \case
        Ident.Free text -> text
        Ident.Fixed text -> text
        Ident.Sequence _ padding _ _ val -> T.justifyRight padding '0' (maybe "?" shown val)
        Ident.Existing _ value -> value
        Ident.YYYY n -> shown n
        Ident.YY n -> shown n
        -- the studio shows a month and a weekday as their constructors are spelled
        Ident.MMMM month -> shown month
        Ident.MM month -> T.justifyRight 2 '0' (shown (fromEnum month + 1))
        Ident.Weekday day -> shown day
        Ident.DoM n -> shown n
        Ident.Hour n -> shown n
        Ident.Minute n -> shown n
        Ident.Second n -> shown n
        Ident.DateFrom _ when -> shown (round (when * 1000) :: Integer)

shown :: (Show a) => a -> Text
shown = T.pack . show
