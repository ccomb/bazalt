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

import Commitment.Commitment (Commitment (..))
import Commitment.Fulfilment (Fulfilment (..))
import Configuration.Zone (Zone (SmallcardZone))
import Contract.Contract (Contract (..))
import Control.Applicative ((<|>))
import Control.Monad (void)
import Data.Aeson (FromJSON, ToJSON)
import Data.Foldable (asum, fold, traverse_)
import Data.List (partition, sortOn)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe)
import Data.Scientific (Scientific)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Calendar (Day)
import Data.Time.Clock.POSIX (posixSecondsToUTCTime)
import Data.Time.Format.ISO8601 (iso8601Show)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Event.Event (Event (..))
import GHC.Generics (Generic)
import Gateway.Catalogue.Common (Kind, Ref (..), agentKind, commitmentKind, contractKind, eventKind, found, kindType, lotOf, ref, resourceTypeKind, shown)
import Gateway.Catalogue.Common qualified as Kind (Kind (..))
import Gateway.Operation (About (..), Closed (..), Operation, Refusal (..), ToSchema, command, query)
import Group.Group (Group (type_))
import Hierarchy.Type qualified as HType
import Payload (Payload (..))
import Rea.Balance (stockedBy, unitOf)
import Rea.Calendar (dayOf)
import Rea.Exchange (concerns, moved, promised)
import Rea.Hierarchy (groupsOf, heldBy, isAscendantOf)
import Rea.Name (display)
import Rea.Problem (Problem, describe)
import Rea.Schedule (contractsOf)
import Rea.State (Entered (..), Entry (..), State (..))
import Rea.Status (countsIn, unchecked, waits)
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

data AskStatuses = AskStatuses
    { toCheck :: Maybe Bool
    , agent :: Maybe UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AskStatuses

data MarkedItem = MarkedItem
    { id :: UUID
    , kind :: Kind
    , name :: Text
    , type_ :: Ref
    , contracts :: [Ref]
    , moves :: Maybe Moves
    , status :: StatusShown
    , counts :: Bool
    , enteredBy :: Maybe Ref
    , enteredAt :: Maybe Text
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed MarkedItem

-- | What an event moved, or what a commitment promises.
data Moves = Moves
    { provider :: Ref
    , receiver :: Ref
    , resource :: Maybe Ref
    , resourceType :: Ref
    , quantity :: Maybe Scientific
    , day :: Day
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed Moves

data MarkedItems = MarkedItems
    { agent :: Maybe Ref
    , items :: [MarkedItem]
    , leftOut :: Int
    , problems :: [Text]
    }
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
                \\"entered_by\" and \"entered_at\" say who last wrote an item as \"proposed\" or \"auto\", when the interface named an agent, and at what instant: they stay after the answer. \
                \An item that counts, written again otherwise as auto, is \"auto\" again, whoever entered it and whatever was answered: a yes is given to what a person saw. \
                \\"moves\" says what an event moved or a commitment promises: who provides, who receives, what, how much, and the \"day\" it happened or is due. A contract has none. A \"quantity\" that cannot be computed is absent, and \"problems\" says why. What the terms of a contract add to a price is not in it: the schedule gives the whole. \
                \\"contracts\" names what the item belongs to: a contract itself, a commitment its contract, an event those of the commitments it fulfils. It is empty for a delivery nobody promised, and when what the item names is not in the journal, which \"problems\" says too. \
                \\"to_check\" keeps only what still needs a person: what waits for a yes, and what was entered as auto and counts. An item that cannot count any more, since what it needs was cancelled, is not kept. \
                \\"agent\" keeps only what that agent provides or receives, with the contracts it takes part in and those that promise nothing yet; \"left_out\" is the number of items between other agents that it leaves out. \
                \An item entered by a person has no status, counts, and is not listed until one is given to it. Every other operation reads only what counts."
            }
        ( \_ s (i :: AskStatuses) -> do
            traverse_ (found "agent" s.agents) i.agent
            let belongsTo = contractsOf s
                (kept, others) = partition (maybe (const True) (concerns s) i.agent) [u | u <- Map.keys s.statuses, i.toCheck /= Just True || unchecked s u]
            pure
                MarkedItems
                    { agent = ref s agentKind <$> i.agent
                    , items =
                        [ MarkedItem
                            { id = u
                            , kind = shownKind
                            , name = display s SmallcardZone (kindType shownKind) u
                            , type_ = ref s (HType above) type_
                            , contracts = sortOn (\contract -> (contract.name, contract.id)) (map (ref s contractKind) (fold (belongsTo u)))
                            , moves = movesOf s u
                            , status = statusShown status
                            , counts = countsIn s u
                            , enteredBy = ref s agentKind <$> ((.by) =<< entry)
                            , enteredAt = T.pack . iso8601Show . posixSecondsToUTCTime . fromInteger . floor . (.at) <$> entry
                            }
                        | u <- kept
                        , let entry = Map.lookup u s.entered
                        , Just status <- [Map.lookup u s.statuses]
                        , Just (shownKind, above, type_) <- [typeOf s u]
                        ]
                    , leftOut = length others
                    , problems = [(ref s (kindType shownKind) u).name <> ": " <> describe problem | u <- kept, Just (shownKind, _, _) <- [typeOf s u], Left problem <- [void (belongsTo u), traverse_ void (quantityOf s u)]]
                    }
        )

-- | The kind of an item that can have a status, with its type and the kind of that one.
typeOf :: State -> UUID -> Maybe (Kind, HType.Type, UUID)
typeOf s u =
    asum
        [ (\e -> (Kind.Event, HType.EventType, e.type_)) <$> Map.lookup u s.events
        , (\c -> (Kind.Commitment, HType.CommitmentType, c.type_)) <$> Map.lookup u s.commitments
        , (\c -> (Kind.Contract, HType.ContractType, c.type_)) <$> Map.lookup u s.contracts
        ]

-- | How much an event moved or a commitment promises. It reads no other event and no other commitment, so what waits is computed as what counts.
quantityOf :: State -> UUID -> Maybe (Either Problem Rational)
quantityOf s u = (moved s <$> Map.lookup u s.events) <|> (promised s <$> Map.lookup u s.commitments)

movesOf :: State -> UUID -> Maybe Moves
movesOf s u = ((\e -> moving e.provider e.receiver e.flow e.when) <$> Map.lookup u s.events) <|> ((\c -> moving c.provider c.receiver c.flow c.when) <$> Map.lookup u s.commitments)
  where
    moving from to flow at =
        Moves
            { provider = ref s agentKind from
            , receiver = ref s agentKind to
            , resource = lotOf s (stockedBy flow)
            , resourceType = ref s resourceTypeKind (unitOf (stockedBy flow))
            , quantity = either (const Nothing) (Just . shown) =<< quantityOf s u
            , day = dayOf at
            }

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
                    , proposed = length (filter (waits s) held)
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
