{-# OPTIONS_GHC -Wno-orphans #-}

-- | Random values of every message type, for property tests.
module Arbitrary () where

import Agent.Agent (Agent)
import AgentType.AgentType (AgentType)
import Calendar (Month, Weekday)
import Commitment.Commitment (Commitment)
import Commitment.Fulfilment (Fulfilment)
import CommitmentType.CommitmentType (CommitmentType)
import Configuration (Configuration)
import Configuration.Table qualified as Table
import Configuration.Table.FollowUpColumn (FollowUpColumn)
import Configuration.Table.FollowUpColumn qualified as FollowUpColumn
import Configuration.Table.MovementColumn (MovementColumn)
import Configuration.Table.PositionColumn (PositionColumn)
import Configuration.Table.StatementColumn (StatementColumn)
import Configuration.Table.StockColumn (StockColumn)
import Configuration.Zone (Zone)
import Configuration.Zone.Fragment qualified as Zone
import Contract.Contract (Contract)
import ContractType.ContractType (ContractType)
import ContractType.Term (Amount, Base, Creation, DueStep (..), Effect, Party, Reach, Share (..), Term (..), Trigger)
import Data.Bits ((.&.), (.|.))
import Data.Foldable (toList)
import Data.Ratio ((%))
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Clock.POSIX (POSIXTime)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Event.Event (Event)
import EventType.EventType (EventType, Transfer)
import Expression (Expression (..))
import Expression.Binary qualified as B
import Expression.Deeplink (DeepLink (..))
import Expression.HardLink
import Expression.Observable (Observable)
import Expression.Unary qualified as U
import Expression.ValueSelection (ValueSelection)
import Flow (Flow)
import Generic.Random (genericArbitraryU)
import Group.Group (Group)
import Group.Link qualified as GroupLink
import GroupType.GroupType (GroupType)
import Hierarchy.Type qualified as HType
import Ident.Fragment qualified as Ident
import Ident.Identification (Identification)
import Ident.Identifier (Identifier)
import Ident.IdentifierType (IdentifierType)
import Message (Message)
import MessageFlow (MessageFlow)
import Metadata (Metadata)
import Payload (Connection, Payload, PayloadKind, Role, allKinds)
import Process.Process (Process)
import Process.Reconcile (Reconciliation)
import ProcessType.ProcessType (ProcessType)
import Resource.Resource (Resource)
import ResourceType.Equivalence (Equivalence (Equivalence))
import ResourceType.ResourceType (ResourceType)
import Scope (Scope (..))
import Service (Service)
import Status (Answer, Born, Mark)
import Test.QuickCheck hiding ((.&.))
import Tree (TreeType)
import Type (Type)
import Typed.Type qualified as TType
import Value.Value (Value)
import Value.ValueType (ValueType)

-- Primitives, at the resolution of the domain.

{- | Version 4 UUIDs, the only ones Bazalt creates (and the only ones the
Elm side accepts).
-}
instance Arbitrary UUID where
    arbitrary = v4 <$> arbitrary <*> arbitrary <*> arbitrary <*> arbitrary
      where
        v4 a b c = UUID.fromWords a ((b .&. 0xFFFF0FFF) .|. 0x00004000) ((c .&. 0x3FFFFFFF) .|. 0x80000000)

instance Arbitrary Text where
    arbitrary = T.pack <$> arbitrary
    shrink = fmap T.pack . shrink . T.unpack

-- | Instants to the millisecond, between 1970 and 2100.
instance {-# OVERLAPPING #-} Arbitrary POSIXTime where
    arbitrary = (/ 1000) . fromInteger <$> choose (0, 4102444800000)

-- | Rationals whose parts fit a JavaScript number exactly.
instance {-# OVERLAPPING #-} Arbitrary Rational where
    arbitrary = (%) <$> choose (-limit, limit) <*> choose (1, limit)
      where
        limit = 2 ^ (53 :: Int)

-- Recursive types, whose depth shrinks with the size.

instance Arbitrary Scope where
    arbitrary = sized go
      where
        go 0 = oneof leaves
        go n = oneof $ leaves ++ [And <$> half <*> half, Or <$> half <*> half, Not <$> go (n - 1)]
          where
            half = go (n `div` 2)
        leaves =
            [ pure Empty
            , pure Anything
            , IsItem <$> arbitrary <*> arbitrary
            , HasUserType <$> arbitrary <*> arbitrary
            , HasType <$> arbitrary
            , Identified <$> arbitrary
            ]

instance Arbitrary Expression where
    arbitrary = sized go
      where
        go 0 = Leaf <$> arbitrary
        go n =
            oneof
                [ Leaf <$> scale (`div` 2) arbitrary
                , Unary <$> arbitrary <*> go (n - 1)
                , Binary <$> arbitrary <*> go (n `div` 2) <*> go (n `div` 2)
                ]

instance Arbitrary DeepLink where
    arbitrary = sized go
      where
        go 0 = oneof [pure Null, EndPoint <$> arbitrary <*> arbitrary]
        go n = oneof [pure Null, EndPoint <$> scale (`div` 2) arbitrary <*> arbitrary, Link <$> arbitrary <*> go (n - 1)]

-- | A kind is one of those the payloads have: no other can be built.
instance Arbitrary PayloadKind where
    arbitrary = elements (toList allKinds)

-- Everything else, from its structure.

instance Arbitrary Agent where arbitrary = genericArbitraryU
instance Arbitrary AgentLink where arbitrary = genericArbitraryU
instance Arbitrary AgentType where arbitrary = genericArbitraryU
instance Arbitrary AgentTypeLink where arbitrary = genericArbitraryU
instance Arbitrary B.Operator where arbitrary = genericArbitraryU
instance Arbitrary Commitment where arbitrary = genericArbitraryU
instance Arbitrary CommitmentLink where arbitrary = genericArbitraryU
instance Arbitrary CommitmentType where arbitrary = genericArbitraryU
instance Arbitrary CommitmentTypeLink where arbitrary = genericArbitraryU
instance Arbitrary Configuration where arbitrary = genericArbitraryU
instance Arbitrary Connection where arbitrary = genericArbitraryU
instance Arbitrary Contract where arbitrary = genericArbitraryU
instance Arbitrary ContractLink where arbitrary = genericArbitraryU
instance Arbitrary ContractType where arbitrary = genericArbitraryU
instance Arbitrary ContractTypeLink where arbitrary = genericArbitraryU
instance Arbitrary Event where arbitrary = genericArbitraryU
instance Arbitrary EventLink where arbitrary = genericArbitraryU
instance Arbitrary EventType where arbitrary = genericArbitraryU
instance Arbitrary EventTypeLink where arbitrary = genericArbitraryU
instance Arbitrary Flow where arbitrary = genericArbitraryU
instance Arbitrary Group where arbitrary = genericArbitraryU
instance Arbitrary GroupLink where arbitrary = genericArbitraryU
instance Arbitrary GroupLink.Link where arbitrary = genericArbitraryU
instance Arbitrary GroupType where arbitrary = genericArbitraryU
instance Arbitrary GroupTypeLink where arbitrary = genericArbitraryU
instance Arbitrary HardLink where arbitrary = genericArbitraryU
instance Arbitrary Ident.Fragment where arbitrary = genericArbitraryU
instance Arbitrary Identification where arbitrary = genericArbitraryU
instance Arbitrary Identifier where arbitrary = genericArbitraryU
instance Arbitrary IdentifierType where arbitrary = genericArbitraryU
instance Arbitrary Month where arbitrary = genericArbitraryU

instance Arbitrary Weekday where arbitrary = genericArbitraryU

instance Arbitrary Message where arbitrary = genericArbitraryU
instance Arbitrary MessageFlow where arbitrary = genericArbitraryU
instance Arbitrary Metadata where arbitrary = genericArbitraryU
instance Arbitrary Observable where arbitrary = genericArbitraryU
instance Arbitrary Payload where arbitrary = genericArbitraryU
instance Arbitrary Process where arbitrary = genericArbitraryU
instance Arbitrary ProcessLink where arbitrary = genericArbitraryU
instance Arbitrary ProcessType where arbitrary = genericArbitraryU
instance Arbitrary ProcessTypeLink where arbitrary = genericArbitraryU
instance Arbitrary Reconciliation where arbitrary = genericArbitraryU
instance Arbitrary Born where arbitrary = genericArbitraryU
instance Arbitrary Answer where arbitrary = genericArbitraryU
instance Arbitrary Mark where arbitrary = genericArbitraryU
instance Arbitrary Fulfilment where arbitrary = genericArbitraryU

-- between two different types, for a factor above zero: the only ones that are read back
instance Arbitrary Equivalence where
    arbitrary = uncurry Equivalence <$> (arbitrary `suchThat` uncurry (/=)) <*> (getPositive <$> arbitrary) <*> arbitrary

instance Arbitrary Transfer where arbitrary = genericArbitraryU

-- a term never ends before it starts
instance Arbitrary Term where
    arbitrary = (\term -> term{ended = max (since term) <$> ended term}) <$> genericArbitraryU

instance Arbitrary Trigger where arbitrary = genericArbitraryU
instance Arbitrary Effect where arbitrary = genericArbitraryU
instance Arbitrary Amount where arbitrary = genericArbitraryU

-- rounded to a step above zero
instance Arbitrary Share where arbitrary = Share <$> arbitrary <*> (getPositive <$> arbitrary)

instance Arbitrary Base where arbitrary = genericArbitraryU
instance Arbitrary Creation where arbitrary = genericArbitraryU
instance Arbitrary Party where arbitrary = genericArbitraryU

-- a day of the month is one a month can have
instance Arbitrary DueStep where arbitrary = oneof [AddDays <$> arbitrary, pure EndOfMonth, NextDayOfMonth <$> chooseInt (1, 31)]

instance Arbitrary Reach where arbitrary = genericArbitraryU
instance Arbitrary Resource where arbitrary = genericArbitraryU
instance Arbitrary ResourceLink where arbitrary = genericArbitraryU
instance Arbitrary ResourceType where arbitrary = genericArbitraryU
instance Arbitrary ResourceTypeLink where arbitrary = genericArbitraryU
instance Arbitrary Role where arbitrary = genericArbitraryU
instance Arbitrary Service where arbitrary = genericArbitraryU
instance Arbitrary TreeType where arbitrary = genericArbitraryU
instance Arbitrary Type where arbitrary = genericArbitraryU

instance Arbitrary TType.Type where arbitrary = genericArbitraryU

instance Arbitrary HType.Type where arbitrary = genericArbitraryU
instance Arbitrary U.Operator where arbitrary = oneof [pure U.Neg, pure U.Inv, U.Round . getPositive <$> arbitrary <*> elements [minBound ..]]
instance Arbitrary Value where arbitrary = genericArbitraryU
instance Arbitrary ValueSelection where arbitrary = genericArbitraryU
instance Arbitrary ValueType where arbitrary = genericArbitraryU
instance Arbitrary Table.Table where arbitrary = genericArbitraryU
instance Arbitrary Table.Rows where arbitrary = genericArbitraryU
instance Arbitrary Table.Side where arbitrary = genericArbitraryU

-- a table shows at least one column
instance Arbitrary Table.ScheduleRows where arbitrary = (\(Table.ScheduleRows side partner resourceType shown gathered opens) column -> Table.ScheduleRows side partner resourceType (column : shown) gathered opens) <$> genericArbitraryU <*> arbitrary
instance Arbitrary Table.ScheduleShown where arbitrary = genericArbitraryU
instance Arbitrary Table.ScheduleColumn where arbitrary = genericArbitraryU
instance Arbitrary Table.ProcessRows where arbitrary = (\(Table.ProcessRows valuedIn under shown gathered) column -> Table.ProcessRows valuedIn under (column : shown) gathered) <$> genericArbitraryU <*> arbitrary
instance Arbitrary Table.ProcessShown where arbitrary = genericArbitraryU
instance Arbitrary Table.ProcessColumn where arbitrary = genericArbitraryU
instance Arbitrary Table.FollowUpRows where arbitrary = (\(Table.FollowUpRows contract side shown gathered opens proposedToo) column -> Table.FollowUpRows contract side (column : [Table.FollowUpShown FollowUpColumn.Status mempty | proposedToo] <> shown) gathered opens proposedToo) <$> genericArbitraryU <*> arbitrary
instance Arbitrary Table.FollowUpShown where arbitrary = genericArbitraryU
instance Arbitrary Table.Asked where arbitrary = genericArbitraryU
instance Arbitrary FollowUpColumn where arbitrary = genericArbitraryU
instance Arbitrary Table.StatementRows where arbitrary = (\(Table.StatementRows side partner resourceType openOnly shown gathered) column -> Table.StatementRows side partner resourceType openOnly (column : shown) gathered) <$> genericArbitraryU <*> arbitrary
instance Arbitrary Table.StatementShown where arbitrary = genericArbitraryU
instance Arbitrary StatementColumn where arbitrary = genericArbitraryU
instance Arbitrary Table.StockRows where arbitrary = (\(Table.StockRows resourceType counted shown gathered) column -> Table.StockRows resourceType counted (column : shown) gathered) <$> genericArbitraryU <*> arbitrary
instance Arbitrary Table.Counted where arbitrary = genericArbitraryU
instance Arbitrary Table.StockShown where arbitrary = genericArbitraryU
instance Arbitrary StockColumn where arbitrary = genericArbitraryU
instance Arbitrary Table.PositionRows where arbitrary = (\(Table.PositionRows towards shown gathered) column -> Table.PositionRows towards (column : shown) gathered) <$> genericArbitraryU <*> arbitrary
instance Arbitrary Table.PositionShown where arbitrary = genericArbitraryU
instance Arbitrary PositionColumn where arbitrary = genericArbitraryU
instance Arbitrary Table.MovementRows where arbitrary = (\(Table.MovementRows since resourceType shown) column -> Table.MovementRows since resourceType (column : shown)) <$> genericArbitraryU <*> arbitrary
instance Arbitrary Table.MovementShown where arbitrary = genericArbitraryU
instance Arbitrary Table.Since where arbitrary = genericArbitraryU
instance Arbitrary MovementColumn where arbitrary = genericArbitraryU
instance Arbitrary Zone where arbitrary = genericArbitraryU
instance Arbitrary Zone.Fragment where arbitrary = genericArbitraryU
