{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

module NameSpec (spec) where

import Agent.Agent (Agent (Agent))
import Arbitrary ()
import Association
import Commitment.Commitment (Commitment (Commitment))
import Configuration (Configuration (..))
import Configuration.Zone (Zone (..))
import Configuration.Zone.Fragment qualified as Zone
import Data.Containers.ListUtils (nubOrd)
import Data.Data (Data, Typeable, cast, gmapT, toConstr)
import Data.Function (on)
import Data.List (nubBy)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Expression (Expression (..))
import Expression.Observable (Observable (..))
import Group.Group (Group (Group))
import Ident.Fragment qualified as Ident
import Ident.Identifier (Identifier (..))
import Ident.IdentifierType qualified as IdentifierType
import Payload (Payload (..))
import Process.Process (Process (Process))
import Process.Reconcile (Reconciliation (Reconciliation))
import Rea.Calendar (dayOf)
import Rea.Eval (eval)
import Rea.Name (display, identifiersOf, render)
import Rea.Name qualified as Name
import Rea.Scope (member)
import Rea.State (State, apply, empty)
import Rea.State qualified as State
import Scope (Scope (..))
import Test.Hspec (Spec, it, shouldBe)
import Test.Hspec.QuickCheck (prop)
import Test.QuickCheck (within)
import Type (Type (..))
import Typed.Type qualified as TType
import Value.Value qualified as Value

card :: State -> Type -> UUID -> Text
card s = display s SmallcardZone

spec :: Spec
spec = do
    it "shows each item under the name written for it" $ do
        card association agents alix `shouldBe` "Alix"
        card association agents hillWalkers `shouldBe` "Hill Walkers"
        card association agentTypes person `shouldBe` "Person"
        card association agentTypes associationType `shouldBe` "Association"
        card association groupTypes employmentType `shouldBe` "Employment type"
        card association groups partTime `shouldBe` "Part-time"
        card association groups step3 `shouldBe` "Step 3"
        card association resourceTypes euro `shouldBe` "Euro"
        card association eventTypes membershipEvents `shouldBe` "Membership"
    it "shows a membership from what flows, who receives and who provides" $
        card association events alixMembership `shouldBe` "Membership of Alix to Hill Walkers"
    it "shows the uuid of an item when no display is configured for it" $ do
        card association (TType TType.Contract) (nth 99) `shouldBe` UUID.toText (nth 99)
    it "shows in the menu the small card title of an item, until a menu title is configured" $ do
        display association MenuZone agents alix `shouldBe` "Alix"
        let withMenu = apply (Configured (ZoneDisplay MenuZone [Zone.Fixed "Agent"] (HasType agents))) association
        display withMenu MenuZone agents alix `shouldBe` "Agent"
    it "shows an item as configured for anything when nothing closer is configured" $ do
        let forAnything = apply (Configured (ZoneDisplay SmallcardZone [Zone.Fixed "Any"] Anything)) association
        -- a contract has no display of its own in this journal, an agent has the one of its kind
        card forAnything (TType TType.Contract) (nth 99) `shouldBe` "Any"
        card forAnything agents alix `shouldBe` "Alix"
    it "shows the uuid of an item its display gives nothing for" $ do
        let byName = apply (Configured (ZoneDisplay SmallcardZone [Zone.IdentifierName "Name"] Anything)) association
        card byName (TType TType.Contract) (nth 99) `shouldBe` UUID.toText (nth 99)
    it "prefers the display of the item, then of its type, then of a parent type, then of its kind" $ do
        let sam = nth 12
            byKind = after [AddedAgent (Agent TType.Agent sam volunteer), named agents sam "Sam"]
            byParentType = apply (Configured (ZoneDisplay SmallcardZone [Zone.Fixed "A person: ", Zone.IdentifierName "Name"] (HasUserType agents person))) byKind
            byType = apply (Configured (ZoneDisplay SmallcardZone [Zone.Fixed "A volunteer"] (HasUserType agents volunteer))) byParentType
            byItem = apply (Configured (ZoneDisplay SmallcardZone [Zone.Fixed "Sam himself"] (IsItem agents sam))) byType
        card byKind agents sam `shouldBe` "Sam"
        card byParentType agents sam `shouldBe` "A person: Sam"
        card byParentType agents hillWalkers `shouldBe` "Hill Walkers"
        card byType agents sam `shouldBe` "A volunteer"
        card byType agents alix `shouldBe` "A person: Alix"
        card byItem agents sam `shouldBe` "Sam himself"
    it "shows the names of the groups an item is in" $ do
        let s = after [Configured (ZoneDisplay MenuZone [Zone.GroupIdentifierName (HasType groups) "Name"] (HasType agents))]
        display s MenuZone agents alix `shouldBe` "Part-time, Step 3"
    it "shows a group after its parent, and ends on a group that is its own ancestor" $ do
        let north = nth 26
            northEast = nth 27
            nested =
                after
                    [ DefinedGroup (Group TType.Group north employmentType Nothing Anything)
                    , named groups north "North"
                    , DefinedGroup (Group TType.Group northEast employmentType (Just north) Anything)
                    , named groups northEast "East"
                    , Configured (ZoneDisplay SmallcardZone [Zone.Parent, Zone.Fixed "/", Zone.IdentifierName "Name"] (HasType groups))
                    ]
            looped = apply (DefinedGroup (Group TType.Group north employmentType (Just northEast) Anything)) nested
        card nested groups northEast `shouldBe` "/North/East"
        card looped groups northEast `shouldBe` UUID.toText northEast <> "/North/East"
    it "shows the quantity of a commitment, or why it has none" $ do
        let promise = nth 60
            promised qty =
                after
                    [ AddedCommitment (Commitment TType.Commitment promise 0 0 qty (nth 61) hillWalkers alix membershipFlow Nothing Nothing Nothing)
                    , Configured (ZoneDisplay SmallcardZone [Zone.Quantity, Zone.Fixed " x ", Zone.Flow] (HasType (TType TType.Commitment)))
                    ]
        card (promised (Leaf (Constant "2.5"))) (TType TType.Commitment) promise `shouldBe` "5/2 x Membership"
        card (promised (Leaf (Constant "some"))) (TType TType.Commitment) promise
            `shouldBe` "\"some\" is not a number. It should look like an integer, a decimal, a fraction or a percentage. x Membership"
    it "shows a process as the list of the events assigned to it" $ do
        let renewal = nth 50
            processes = TType TType.Process
            configuredFor = after [Configured (ZoneDisplay SmallcardZone [Zone.EventList " x " " + "] (HasType processes)), AddedProcess (Process TType.Process renewal (nth 51))]
            assigned = apply (Reconciled (Reconciliation (1 / 2) alixMembership renewal)) configuredFor
        card configuredFor processes renewal `shouldBe` "(empty)"
        card assigned processes renewal `shouldBe` "0.5 x Membership of Alix to Hill Walkers"
    it "shows the uuid of a commitment or an event the state does not hold, where its name would read it" $ do
        let renewal = nth 50
            processes = TType TType.Process
            commitments = TType TType.Commitment
            neverEntered =
                after
                    [ Configured (ZoneDisplay SmallcardZone [Zone.EventList " x " " + "] (HasType processes))
                    , Configured (ZoneDisplay SmallcardZone [Zone.Fixed "Event received by ", Zone.Receiver] (HasType events))
                    , Configured (ZoneDisplay SmallcardZone [Zone.Quantity, Zone.Fixed " x ", Zone.Flow] (HasType commitments))
                    , AddedProcess (Process TType.Process renewal (nth 51))
                    , Reconciled (Reconciliation (1 / 2) (nth 61) renewal)
                    ]
            event = UUID.toText (nth 61)
            neverPromised = UUID.toText (nth 60)
        card neverEntered processes renewal `shouldBe` "0.5 x Event received by " <> event
        card neverEntered commitments (nth 60) `shouldBe` neverPromised <> " x " <> neverPromised
    it "lists the identifiers written for an item, and a blank one for each it should have" $ do
        let sam = nth 12
            withSam = after [AddedAgent (Agent TType.Agent sam person)]
        identifiersOf association agents alix `shouldBe` [Identifier agents alix "Name" [Ident.Free "Alix"]]
        identifiersOf withSam agents sam `shouldBe` [Identifier agents sam "Name" [Ident.Free ""]]
    it "writes an identifier as its fragments one after the other" $
        render (Identifier agents alix "Number" [Ident.Fixed "M-", Ident.YYYY 2031, Ident.Fixed "-", Ident.Sequence "members" 4 1 1 (Just 42), Ident.Sequence "members" 4 1 1 Nothing])
            `shouldBe` "M-2031-0042000?"
    prop "finds the identifiers of a name by their key as by reading them all, in the same order" $ \payloads ->
        let s = foldl' (flip apply) empty (map entangle (payloads :: [Payload]) <> journal)
            readAll name us = T.intercalate ", " [render i | i <- Map.elems s.identifiers, i.name == name, i.for `elem` us]
            names = nubOrd (map (.name) (Map.elems s.identifiers))
            bearers = map (.for) (Map.elems s.identifiers)
         in [Name.named s name us | name <- names, us <- bearers : map pure bearers] `shouldBe` [readAll name us | name <- names, us <- bearers : map pure bearers]
    prop "answers every question about a state built from any facts, however they refer to each other" $ \payloads ->
        within 5000000 $
            let s = foldl' (flip apply) empty (map entangle (payloads :: [Payload]))
                answers =
                    [T.length (display s zone t u) | zone <- [SmallcardZone, MenuZone], t <- kinds, u <- few]
                        <> [either (const 0) (const 1) (eval s (dayOf v.since) v.for v.expr) | v <- Map.elems s.values]
                        <> [length (identifiersOf s t u) | t <- kinds, u <- few]
                        <> [fromEnum (member s t u idType.scope) | t <- kinds, u <- few, idType <- Map.elems s.identifierTypes]
             in sum answers >= 0
  where
    kinds = map TType [minBound ..] <> map HType [minBound ..]

{- | The same fact over two uuids and one name only, so that items are
their own parents, values refer to themselves and one uuid is of several
kinds: what no honest journal holds.
-}
entangle :: (Data a) => a -> a
entangle = gmapT entangle . as fewer . as shorter . as briefer
  where
    -- change the value when it is of the type the change is about
    as :: (Data a, Typeable b) => (b -> b) -> a -> a
    as change x = fromMaybe x (cast . change =<< cast x)
    fewer :: UUID -> UUID
    fewer u = let (_, _, _, w) = UUID.toWords u in nth (w `mod` 2)
    shorter :: Text -> Text
    shorter = const "7"
    -- a name that cites other names grows with the product of their fragments: a display drawn with dozens of them gives a text of millions of characters
    briefer :: [Zone.Fragment] -> [Zone.Fragment]
    briefer = nubBy ((==) `on` toConstr)

few :: [UUID]
few = map nth [0, 1]
