{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The operations that sort items into groups and give them figures: the
step of a member on a scale and the index that step carries, the family of a
product, the region of a customer.
-}
module Gateway.Catalogue.Group (
    grouping,
    Factor,
    productOf,
    roundedBy,
    roundedByFigure,
    stepFigure,
) where

import Data.Aeson (FromJSON)
import Data.List (sort)
import Data.Map.Strict qualified as Map
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Calendar (Day)
import Data.Time.Format.ISO8601 (iso8601Show)
import Data.UUID (UUID)
import Expression (Expression (Binary, Leaf, Unary))
import Expression.Binary (Operator (Multiply))
import Expression.Deeplink (DeepLink (EndPoint, Link))
import Expression.HardLink (AgentLink (AgentGroup), CommitmentLink (CommitmentProvider, CommitmentReceiver), HardLink (AgentLink, CommitmentLink))
import Expression.Observable (Observable (ObsLink, Variable))
import Expression.Unary qualified as U
import GHC.Generics (Generic)
import Gateway.Catalogue.Common (Kind, Quantity, constant, exact, found, instant, kindType, namedBy, naming, today, written)
import Gateway.Operation (About (..), Closed (..), Operation, Refusal (..), ToSchema, command, derivedUuid)
import Group.Group qualified as Group
import Group.Link qualified as GroupLink
import GroupType.GroupType qualified as GroupType
import Hierarchy.Type qualified as HType
import Payload (Payload (AddedGroupType, AddedValue, AddedValueType, DefinedGroup, Grouped, Ungrouped))
import Rea.Calendar (dayOf)
import Rea.Eval (Figure (..), figuresOf)
import Rea.Hierarchy (groupsOn)
import Rea.State (Entry (..), LinkKey (..), Standing (..), State (..))
import Scope (Scope (Anything, HasType, HasUserType))
import Tree qualified
import Type (Type (..))
import Typed.Type qualified as TType
import Value.Value (Value (..))
import Value.ValueType (ValueType (..))

grouping :: [Operation State]
grouping = [addGroupType, addGroup, putInGroup, takeOutOfGroup, setFigure]

data AddGroupType = AddGroupType
    { name :: Text
    , parent :: Maybe UUID
    , onePerItem :: Bool
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AddGroupType

addGroupType :: Operation State
addGroupType =
    command
        About
            { name = "add_group_type"
            , title = "Add a group type"
            , description =
                "Add a way of sorting items into groups: the steps of a scale, the kinds of employment, the families of products, the regions of customers. \
                \\"one_per_item\" says whether an item is in one group of this type at most (a member is on one step) or may be in several (a product under several labels). \
                \\"parent\" is the identifier of the broader group type, when there is one. The identifier of the new type is the \"uuid\" of the first fact written."
            }
        ( \context s (i :: AddGroupType) ->
            let u = derivedUuid context "group type"
             in AddedGroupType (GroupType.GroupType HType.GroupType u i.parent i.onePerItem Tree.Flat) `namedBy` naming s (HType HType.GroupType) u i.name
        )

data AddGroup = AddGroup
    { name :: Text
    , type_ :: UUID
    , holds :: Maybe Kind
    , ofType :: Maybe UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AddGroup

addGroup :: Operation State
addGroup =
    command
        About
            { name = "add_group"
            , title = "Add a group"
            , description =
                "Add one group of a group type: the step 7 of the scale, the full-time employment, the family of tropical fruits. \
                \\"holds\" is the kind of items it sorts (agent, resource_type, ...), and \"of_type\" narrows it to the items of one type of that kind: \
                \a group of agents of the type Person. Without \"holds\" the group may hold items of any kind: the approval that names a supplier and \
                \the article it is approved for. This says what the group may hold; put_in_group says which items are in it. \
                \A group can carry figures (set_figure), which the quantity of a commitment type can read. \
                \The identifier of the new group is the \"uuid\" of the first fact written."
            }
        ( \context s (i :: AddGroup) -> do
            let u = derivedUuid context "group"
            scope <- case (kindType <$> i.holds, i.ofType) of
                (Nothing, Nothing) -> Right Anything
                (Nothing, Just _) -> Left (InvalidInput "\"of_type\" narrows the kind given in \"holds\": give \"holds\" too, or leave \"of_type\" out.")
                (Just held, Nothing) -> Right (HasType held)
                (Just held, Just kind) -> Right (HasUserType held kind)
            DefinedGroup (Group.Group TType.Group u i.type_ Nothing scope) `namedBy` naming s (TType TType.Group) u i.name
        )

data PutInGroup = PutInGroup
    { item :: UUID
    , group :: UUID
    , since :: Maybe Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed PutInGroup

putInGroup :: Operation State
putInGroup =
    command
        About
            { name = "put_in_group"
            , title = "Put an item in a group"
            , description =
                "Say that an item is in a group: this member is on the step 7, this product is a tropical fruit. \"item\" is the identifier of any item \
                \of the journal, \"group\" the identifier of the group. When the type of the group lets an item be in one group only, \
                \the item leaves the group of that type it was in: a member put on the step 8 is no longer on the step 7. \
                \\"since\" is the day the item is in the group from: a quantity is computed with the groups of the day it was agreed on, \
                \so a member who moves to another step on 1 March keeps the fees agreed before. Without \"since\" the item is in the group \
                \from the beginning, which corrects where it was put that way: every quantity computed from it changes, those already agreed included. \
                \A move entered for a wrong day is taken back by putting the item again, from that same day, in the group it was in."
            }
        ( \_ s (i :: PutInGroup) -> do
            entry <- found "item" s.index i.item
            into <- found "group" s.groups i.group
            kind <- found "group type" s.groupTypes into.type_
            let from = maybe 0 instant i.since
                link = GroupLink.Link entry.kind i.item
                rival group = kind.unique && group /= i.group && fmap (.type_) (Map.lookup group s.groups) == Just into.type_
                -- from that instant the item leaves the group of that type it is in by then
                left = [Ungrouped (link group from) | group <- groupsOn (dayOf from) s i.item, rival group]
                -- and it is in this one until it enters the next group of that type, when it was put in one for a later day
                later = [since | (LinkKey item group since, way) <- Map.toList s.grouped, item == i.item, rival group, since > from, way == In]
            pure (left <> [Grouped (link i.group from)] <> [Ungrouped (link i.group next) | next <- take 1 (sort later)])
        )

takeOutOfGroup :: Operation State
takeOutOfGroup =
    command
        About
            { name = "take_out_of_group"
            , title = "Take an item out of a group"
            , description =
                "Say that an item is no longer in a group it is in. \"item\" is the identifier of the item, \"group\" the identifier of the group, \
                \and \"since\" the day it is out of the group from: a day on which it is in the group. Without \"since\" it is out from the beginning. \
                \It is out until the next day it was put in the group from, if there is one. \
                \This does not take back a move between two groups of a type that lets an item be in one only: \
                \to take such a move back, put the item again, from the same day, in the group it was in."
            }
        -- the rules refuse it when the item is not in the group on that day
        (\_ s (i :: PutInGroup) -> (\entry -> [Ungrouped (GroupLink.Link entry.kind i.item i.group (maybe 0 instant i.since))]) <$> found "item" s.index i.item)

data SetFigure = SetFigure
    { on :: UUID
    , name :: Text
    , value :: Maybe Quantity
    , day :: Maybe Day
    , since :: Maybe Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed SetFigure

{- | The first figure of a name on an item of a type also says that the items
of that type carry such a figure, as the first name does for a kind.
-}
setFigure :: Operation State
setFigure =
    command
        About
            { name = "set_figure"
            , title = "Give an item a figure"
            , description =
                "Give an item a named number that formulas can read: the index 600 of a step, the rate 0.4 of a kind of employment. \
                \\"on\" is the identifier of the item (often a group), \"name\" the name of the figure, the same on every item that carries one \
                \(\"Index\" on each step), and \"value\" the number. \
                \The quantity of a commitment type reads a figure by this name, so spell it there as here. \
                \\"since\" is the day the figure holds from: a commitment reads the figures that hold on the day it was agreed, \
                \so a rate that changes on 1 January leaves what was agreed before as it is. Without \"since\" the figure holds from the beginning, \
                \and setting it again that way corrects it: every quantity computed from it changes, those already agreed included, \
                \up to the next day the figure was set from: a value set from a later day is kept. \
                \A figure set from a day is corrected by naming that same day again. \
                \A figure can be a day and not a number: give \"day\" in place of \"value\", the best-before day of a lot. \
                \A day is not a number: a formula that reads it, or a cost split by it, is refused. So a name that holds a number on an item is refused a day, and a name that holds a day a number. \
                \figures reads a day back with the days left to it, and setting it again corrects it."
            }
        ( \context s (i :: SetFigure) -> do
            entry <- found "item" s.index i.on
            let carriers = maybe (HasType entry.kind) (HasUserType entry.kind) entry.above
                setup = [AddedValueType (ValueType i.name (Leaf (Variable i.name "")) carriers True) | not (any (\t -> t.name == i.name && t.scope == carriers) (Map.elems s.valueTypes))]
            let already = [figure | (v, Right figure) <- figuresOf s (today context) i.on, v.name == i.name]
                isDay = \case
                    OnDay _ _ -> True
                    Amount _ -> False
            said <- case (i.value, i.day) of
                (Just value, Nothing)
                    | any isDay already -> Left (InvalidInput ("The figure \"" <> i.name <> "\" of this item is a day: give \"day\", or another name for the number."))
                    | otherwise -> Right (written value)
                (Nothing, Just day)
                    | not (all isDay already) -> Left (InvalidInput ("The figure \"" <> i.name <> "\" of this item is a number that formulas may read: give \"value\", or another name for the day."))
                    | otherwise -> Right (T.pack (iso8601Show day))
                (Just _, Just _) -> Left (InvalidInput "A figure is a number or a day: give \"value\" or \"day\", not both.")
                (Nothing, Nothing) -> Left (InvalidInput "A figure is a number or a day: give \"value\" or \"day\".")
            pure (setup <> [AddedValue (Value entry.kind i.on i.name (Leaf (Variable i.name said)) (maybe 0 instant i.since))])
        )

-- ---------------------------------------------------------------------------
-- A quantity that follows from figures
-- ---------------------------------------------------------------------------

-- | Where a factor of a quantity comes from.
data Source = Number | Figure | OwnFigure
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Source

-- | The side of a commitment that carries a figure, itself or through a group it is in.
data Side = Provider | Receiver
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Side

-- | One factor of the quantity a commitment type computes.
data Factor = Factor
    { from :: Source
    , number :: Maybe Quantity
    , figure :: Maybe Text
    , of_ :: Maybe Side
    , groupType :: Maybe UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed Factor

factor :: Factor -> Either Refusal Expression
factor f = case (f.from, f.number, f.figure, f.of_, f.groupType) of
    (Number, Just n, Nothing, Nothing, Nothing) -> Right (constant n)
    (Figure, Nothing, Just name, Just side, Just groupType) ->
        Right . Leaf . ObsLink . Link (CommitmentLink (party side)) . Link (AgentLink AgentGroup) $ EndPoint (HasUserType (TType TType.Group) groupType) name
    (OwnFigure, Nothing, Just name, Just side, Nothing) ->
        Right . Leaf . ObsLink . Link (CommitmentLink (party side)) $ EndPoint (HasType (TType TType.Agent)) name
    (Number, _, _, _, _) -> Left (InvalidInput "A factor that is a number has a \"number\" and nothing else.")
    (Figure, _, _, _, _) -> Left (InvalidInput "A factor that is a figure names the \"figure\", the side it is read \"of\" and the \"group_type\" of the group that carries it, and has no \"number\".")
    (OwnFigure, _, _, _, _) -> Left (InvalidInput "A factor that is an own figure names the \"figure\" and the side it is read \"of\", and nothing else.")
  where
    party side = case side of
        Provider -> CommitmentProvider
        Receiver -> CommitmentReceiver

{- | The factors multiplied together. No factor at all is refused: a quantity
that follows from nothing is not a rule.
-}
productOf :: [Factor] -> Either Refusal Expression
productOf factors =
    traverse factor factors >>= \case
        [] -> Left (InvalidInput "A quantity needs one factor or more.")
        first : others -> Right (foldl (Binary Multiply) first others)

{- | The quantity brought to a multiple of a step. A step of zero or less is
refused where every fact is, by the ontology, as the step of a term is.
-}
roundedBy :: U.Way -> Quantity -> Expression -> Expression
roundedBy way step = Unary (U.Round (exact step) way)

{- | The quantity brought to a multiple of a step that is itself computed, a
figure that holds from a day: the quantity counted in steps, rounded to the
unit, then counted back. A step of zero has no inverse, so the quantity has
no value and says why. A step below zero is not refused, since a formula
cannot tell the sign of a figure: it rounds up for down.
-}
roundedByFigure :: Expression -> U.Way -> Expression -> Expression
roundedByFigure step way quantity = Binary Multiply step (Unary (U.Round 1 way) (Binary Multiply quantity (Unary U.Inv step)))

-- | The step a figure gives. A number is refused: it is the step that never changes, which the ontology checks.
stepFigure :: Factor -> Either Refusal Expression
stepFigure f = case f.from of
    Number -> Left (InvalidInput "\"round_to_figure\" is a figure: for a step that is a number, give \"round_to\".")
    Figure -> factor f
    OwnFigure -> factor f
