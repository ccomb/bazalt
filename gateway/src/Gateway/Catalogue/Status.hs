{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | What is proposed waits for a yes (ADR 0035): the operations that say yes
or no, the list of what was given a status, the list of the groups with
how much of what they hold counts, and what makes every other operation
follow the statuses.
-}
module Gateway.Catalogue.Status (
    marking,
    StatusShown,
    statusShown,
) where

import Commitment.Commitment (Commitment (contract, inReturnFor, uuid, within))
import Commitment.Fulfilment (Fulfilment (..))
import Configuration.Zone (Zone (SmallcardZone))
import Data.Aeson (FromJSON, ToJSON)
import Data.Foldable (traverse_)
import Data.List (partition)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Clock.POSIX (posixSecondsToUTCTime)
import Data.Time.Format.ISO8601 (iso8601Show)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import GHC.Generics (Generic)
import Gateway.Catalogue.Common (Kind, Ref, commitmentKind, contractKind, eventKind, found, ref)
import Gateway.Catalogue.Common qualified as Kind (Kind (..))
import Gateway.Operation (About (..), Closed (..), NoInput (..), Operation, Refusal (..), ToSchema, command, query)
import Group.Group (Group (type_))
import Hierarchy.Type qualified as HType
import Payload (Payload (..))
import Rea.Hierarchy (groupsOf, heldBy, isAscendantOf)
import Rea.Name (display)
import Rea.State (Entered (..), Entry (..), State (..))
import Rea.Status (countsIn)
import Rea.Status qualified
import Status (Mark (..), Status)
import Status qualified
import Type (Type (HType, TType))
import Typed.Type qualified as TType

{- | The operations that say the status of an item, and those that list the
items that have one and the groups with what waits in them. They are the
ones that read the whole state: listed elsewhere, list_groups would read
only what counts and find nothing that waits.
-}
marking :: [Operation State]
marking = [validateItem, cancelItem, listStatuses, listGroups]

newtype MarkItem = MarkItem {id :: UUID}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed MarkItem

validateItem :: Operation State
validateItem =
    command
        About
            { name = "validate_item"
            , title = "Say yes to what is proposed"
            , description =
                "Validate an event, a commitment or a contract that is proposed, or that was entered as auto: from now on the views count it, and the journal says who validated it and when. \
                \\"id\" is its identifier, as list_statuses gives it. One yes carries what the item needs to count and is still proposed: \
                \an event with the commitments it fulfils, a commitment with its contract, the commitment it is exchanged for and the volume it is made within, a contract with its commitments. \
                \It is refused when entering the item now would be: a payment beyond what its debt promises, a call beyond its volume. \
                \An item of another kind has no status and is refused, and so is an agent whose entries are proposed or auto: a person validates."
            }
        (\_ s (i :: MarkItem) -> map (Marked . (`Mark` Status.Validated)) (carried s i.id) <$ markable s i.id)

cancelItem :: Operation State
cancelItem =
    command
        About
            { name = "cancel_item"
            , title = "Say no to what is proposed"
            , description =
                "Cancel an event, a commitment or a contract: the views no longer count it, and it stays in the journal as cancelled, with who said no and when. \
                \Use it to refuse what is proposed. To correct a mistake of entry, remove_item takes the item out instead. \
                \\"id\" is its identifier, as list_statuses gives it. A contract is cancelled with its commitments. \
                \An item that counts is refused when taking it back would be: a commitment that an event fulfils, for instance."
            }
        (\_ s (i :: MarkItem) -> map (Marked . (`Mark` Status.Cancelled)) . (\kind -> [c | kind == contractKind, c <- reverse (inOrder s (boundBy s i.id)), Map.lookup c s.statuses /= Just (Status.Answered Status.Cancelled)] <> [i.id]) <$> markable s i.id)

{- | What one yes validates: the item, and what it needs to count that is
still proposed. A contract comes before its commitments, a commitment after
those it names, an event last: each is checked as it is entered.
-}
carried :: State -> UUID -> [UUID]
carried s asked = filter (`Map.member` s.contracts) reached <> inOrder s (filter (`Map.member` s.commitments) reached) <> filter (`Map.member` s.events) reached
  where
    reached = Set.toList (grow (Set.singleton asked) [asked])
    grow seen = \case
        [] -> seen
        u : rest -> let new = [n | n <- needs u, proposed n, n `Set.notMember` seen] in grow (foldr Set.insert seen new) (new <> rest)
    proposed u = Map.lookup u s.statuses == Just (Status.Born Status.Proposed)
    needs u =
        [f.commitment | f <- Map.elems s.fulfilments, f.event == u]
            <> Rea.Status.needs s u
            <> [d.uuid | d <- Map.elems s.commitments, d.inReturnFor == Just u]
            <> boundBy s u

-- | Those commitments, each after the ones among them that it names.
inOrder :: State -> [UUID] -> [UUID]
inOrder s = go []
  where
    go placed = \case
        [] -> reverse placed
        left -> case partition (all (`elem` placed) . filter (`elem` left) . Rea.Status.needs s) left of
            -- two commitments that name each other cannot be: the rules refuse the second
            ([], stuck) -> reverse placed <> stuck
            (ready, rest) -> go (reverse ready <> placed) rest

-- | The kind of an item that has a status, or why it has none.
markable :: State -> UUID -> Either Refusal Type
markable s u = case (.kind) <$> Map.lookup u s.index of
    Nothing -> Left (NotFound ("No item has the identifier " <> UUID.toText u <> "."))
    Just kind
        | kind `elem` [eventKind, commitmentKind, contractKind] -> Right kind
        | otherwise -> Left (Unprocessable ("The item " <> UUID.toText u <> " is neither an event, nor a commitment, nor a contract: it has no status."))

-- | The commitments of a contract, with the calls made within its volumes.
boundBy :: State -> UUID -> [UUID]
boundBy s contract = [c.uuid | c <- Map.elems s.commitments, (fromMaybe c ((`Map.lookup` s.commitments) =<< c.within)).contract == Just contract]

data StatusShown = Proposed | Validated | Cancelled | Auto
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed StatusShown

data MarkedItem = MarkedItem
    { id :: UUID
    , kind :: Kind
    , name :: Text
    , status :: StatusShown
    , counts :: Bool
    , enteredBy :: Maybe Ref
    , enteredAt :: Maybe Text
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed MarkedItem

newtype MarkedItems = MarkedItems {items :: [MarkedItem]}
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed MarkedItems

listStatuses :: Operation State
listStatuses =
    query
        About
            { name = "list_statuses"
            , title = "List what was given a status"
            , description =
                "List the events, the commitments and the contracts a fact gave a status to: \"proposed\" waits for validate_item or cancel_item, \
                \\"auto\" was entered to count without waiting for a person, \"validated\" and \"cancelled\" got their answer. \
                \\"counts\" says whether the views count the item: the validated and the auto, and a commitment only if its contract, the commitment it is exchanged for and the one it is made within count too. \
                \\"entered_by\" and \"entered_at\" say who entered an item born \"proposed\" or \"auto\", when the interface named an agent, and at what instant: they stay after the answer. \
                \An item entered by a person has no status, counts, and is not listed until one is given to it. Every other operation reads only what counts."
            }
        ( \_ s NoInput ->
            Right . MarkedItems $
                [ MarkedItem{id = u, kind = shown, name = display s SmallcardZone kind u, status = statusShown status, counts = countsIn s u, enteredBy = ref s (TType TType.Agent) <$> ((.by) =<< entry), enteredAt = T.pack . iso8601Show . posixSecondsToUTCTime . (.at) <$> entry}
                | (u, status) <- Map.toList s.statuses
                , let entry = Map.lookup u s.entered
                , Just kind <- [(.kind) <$> Map.lookup u s.index]
                , Just shown <- [lookup kind [(eventKind, Kind.Event), (commitmentKind, Kind.Commitment), (contractKind, Kind.Contract)]]
                ]
        )

newtype ListGroups = ListGroups {type_ :: Maybe UUID}
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed ListGroups

data GroupShown = GroupShown
    { id :: UUID
    , name :: Text
    , type_ :: Ref
    , groups :: [Ref]
    , counting :: Int
    , proposed :: Int
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed GroupShown

newtype GroupsShown = GroupsShown {groups :: [GroupShown]}
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed GroupsShown

listGroups :: Operation State
listGroups =
    query
        About
            { name = "list_groups"
            , title = "List the groups with how much of what they hold counts"
            , description =
                "List the groups, each with its \"type\", the \"groups\" it is itself in, and the number of items it holds: \"counting\" those the views count, \
                \\"proposed\" those that wait for a yes, their own or that of an item they cannot count without. A cancelled item is in neither, nor is one that was taken back. With \"type\", only the groups of that group type or of one below it. \
                \A document read by an assistant is such a group (an invoice, a delivery note), which holds the events read from it: its lines still to check are \"proposed\", \
                \those a person validated or entered are \"counting\", and a group of groups says whether it is a draft or final."
            }
        ( \_ s (i :: ListGroups) -> do
            traverse_ (found "group type" s.groupTypes) i.type_
            Right . GroupsShown $
                [ GroupShown
                    { id = u
                    , name = display s SmallcardZone groupKind u
                    , type_ = ref s (HType HType.GroupType) g.type_
                    , groups = map (ref s groupKind) (filter (`Map.member` s.groups) (groupsOf s u))
                    , counting = length (filter (countsIn s) held)
                    , proposed = length (filter (Rea.Status.waits s) held)
                    }
                | (u, g) <- Map.toList s.groups
                , all (isAscendantOf s g.type_) i.type_
                , let held = heldBy s u
                ]
        )
  where
    groupKind = TType TType.Group

statusShown :: Status -> StatusShown
statusShown = \case
    Status.Born Status.Proposed -> Proposed
    Status.Born Status.Auto -> Auto
    Status.Answered Status.Validated -> Validated
    Status.Answered Status.Cancelled -> Cancelled
