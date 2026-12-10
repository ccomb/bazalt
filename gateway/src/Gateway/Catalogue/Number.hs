{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The operations that number items: an invoice, a member, a lot. A
numbering is an identifier type with a sequence, and the number of an item is
given by the capability that numbers, never by who asks.
-}
module Gateway.Catalogue.Number (
    numberingOperations,
    Numbered (..),
    numbersOf,
) where

import Data.Aeson (FromJSON, ToJSON)
import Data.Foldable (traverse_)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe, isJust, mapMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Data.UUID (UUID)
import GHC.Generics (Generic)
import Gateway.Catalogue.Common (Kind, found, kindType, present)
import Gateway.Operation (About (..), Closed (..), Operation, Refusal (..), ToSchema, command)
import Ident.Fragment (Fragment (..))
import Ident.Identifier (Identifier (..))
import Ident.IdentifierType (IdentifierType (..))
import Payload (Payload (AddedIdentifier, AddedIdentifierType))
import Rea.Name (render)
import Rea.Rules qualified as Rules (typeKind)
import Rea.Scope (member)
import Rea.State (Entry (..), FieldKey (..), State (..))
import Scope (Scope (HasType, HasUserType))
import Type (Type (HType))

numberingOperations :: [Operation State]
numberingOperations = [addNumbering, numberItem]

data AddNumbering = AddNumbering
    { name :: Text
    , kind :: Kind
    , ofType :: Maybe UUID
    , prefix :: Maybe Text
    , digits :: Maybe Int
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AddNumbering

addNumbering :: Operation State
addNumbering =
    command
        About
            { name = "add_numbering"
            , title = "Add a numbering"
            , description =
                "Add a way of numbering the items of one \"kind\", each number following the one before: the invoices (an invoice is a group), the members, the lots. \
                \\"of_type\" is the identifier of the type the numbered items have, itself or a type under it: the group type \"Invoice\", so that no other group takes an invoice number. Without it, every item of the kind can be numbered. \
                \\"name\" names the numbering and its sequence, so two numberings never share a name. \"prefix\" is written before each number, \
                \and \"digits\" pads the number with zeros to that width: the prefix \"F-2026-\" and 4 digits give F-2026-0001, then F-2026-0002. \
                \A number is given to an item with number_item. A sequence per year is a numbering per year."
            }
        ( \_ s (i :: AddNumbering) -> do
            let padding = fromMaybe 0 i.digits
            if padding < 0 || padding > 18
                then Left (InvalidInput "\"digits\" is the width of the number: between 0, for no padding, and 18.")
                else Right ()
            if T.null (T.strip i.name)
                then Left (InvalidInput "\"name\" names the numbering and its sequence: it cannot be empty.")
                else Right ()
            if any (\t -> t.name == i.name || i.name `elem` mapMaybe sequenceName t.fragments) (Map.elems s.identifierTypes)
                then Left (Unprocessable "An identifier or a sequence of that name exists already: a numbering has a name of its own, which is also the name of its sequence.")
                else Right ()
            let kind = kindType i.kind
            -- a type of another kind would make a numbering that numbers nothing
            traverse_ (present s (HType (Rules.typeKind kind))) i.ofType
            pure [AddedIdentifierType (IdentifierType i.name ([Fixed p | p <- maybe [] pure i.prefix] <> [Sequence i.name padding 1 0 Nothing]) (maybe (HasType kind) (HasUserType kind) i.ofType) True False)]
        )

data NumberItem = NumberItem
    { item :: UUID
    , numbering :: Text
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed NumberItem

numberItem :: Operation State
numberItem =
    command
        About
            { name = "number_item"
            , title = "Give an item its number"
            , description =
                "Give the \"item\" the next number of the \"numbering\" (its name, as given to add_numbering): the number of an invoice once it is issued, of a member once admitted. \
                \The number is not chosen here: the capability that numbers gives the next one of the sequence, so two interfaces never give the same. \
                \An item that has a number in this numbering is refused. The answer does not carry the number: read it with list_items, under \"numbers\". \
                \An answer that says \"pending\" means the capability that numbers is not running: the number comes when it is back."
            }
        ( \_ s (i :: NumberItem) -> do
            entry <- found "item" s.index i.item
            let named = [t | t <- numberings s, t.name == i.numbering]
            kept <- case filter (member s entry.kind i.item . (.scope)) named of
                t : _ -> Right t
                [] | null named -> Left (NotFound "No numbering has that name. Name one that exists, or add it with add_numbering under a name no identifier has yet.")
                [] -> Left (Unprocessable "This numbering exists, but it does not number this item: it numbers the items of another kind, or of another type.")
            if Map.member (FieldKey entry.kind i.item kept.name) s.identifiers
                then Left (Unprocessable "This item already has its number in this numbering.")
                else Right [AddedIdentifier (Identifier entry.kind i.item kept.name kept.fragments)]
        )

-- | The identifier types that number: those with a sequence.
numberings :: State -> [IdentifierType]
numberings s = filter (any (isJust . sequenceName) . (.fragments)) (Map.elems s.identifierTypes)

-- | The name of the sequence a fragment is, the key the capability that numbers counts under.
sequenceName :: Fragment -> Maybe Text
sequenceName = \case
    Sequence name _ _ _ _ -> Just name
    Free _ -> Nothing
    Fixed _ -> Nothing
    Existing _ _ -> Nothing
    YYYY _ -> Nothing
    YY _ -> Nothing
    MMMM _ -> Nothing
    MM _ -> Nothing
    Weekday _ -> Nothing
    DoM _ -> Nothing
    Hour _ -> Nothing
    Minute _ -> Nothing
    Second _ -> Nothing
    DateFrom _ _ -> Nothing

-- | A number an item was given.
data Numbered = Numbered
    { numbering :: Text
    , number :: Text
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed Numbered

-- | The numbers an item of that kind was given, by the numberings that number it.
numbersOf :: State -> Type -> UUID -> [Numbered]
numbersOf s kind u = mapMaybe (\t -> Numbered t.name . render <$> Map.lookup (FieldKey kind u t.name) s.identifiers) (filter (member s kind u . (.scope)) (numberings s))
