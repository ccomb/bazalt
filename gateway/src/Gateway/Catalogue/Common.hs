{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

-- | What the operations share: the kinds of items, their names, quantities and days.
module Gateway.Catalogue.Common (
    -- * Kinds of items
    Kind (..),
    kindType,
    agentKind,
    contractKind,
    resourceKind,
    resourceTypeKind,
    eventKind,
    commitmentKind,
    processKind,

    -- * Names
    Ref (..),
    ref,
    lotOf,
    naming,
    namedBy,

    -- * Quantities and days
    Quantity,
    exactly,
    exact,
    constant,
    asked,
    written,
    shown,
    instant,
    today,
    seenOn,

    -- * Looking things up
    flowOf,
    found,
    present,
    unprocessable,
    told,
) where

import Configuration (Configuration (ZoneDisplay))
import Configuration.Zone (Zone (SmallcardZone))
import Configuration.Zone.Fragment qualified as Zone
import Control.Monad (guard)
import Data.Aeson (FromJSON (parseJSON), ToJSON, withScientific)
import Data.Bifunctor (first)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Scientific (Scientific, base10Exponent, floatingOrInteger, formatScientific, normalize, scientific)
import Data.Scientific qualified as Scientific
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Calendar (Day)
import Data.Time.Clock.POSIX (POSIXTime)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Expression (Expression (Leaf))
import Expression.Observable (Observable (Constant, Variable))
import Flow (Flow (..))
import GHC.Generics (Generic)
import Gateway.Operation (Closed (..), Context (..), Refusal (..), ToSchema)
import Hierarchy.Type qualified as HType
import Ident.Fragment qualified as Ident
import Ident.Identifier (Identifier (Identifier))
import Ident.IdentifierType (IdentifierType (..))
import Payload (Payload (..))
import Rea.Balance (Stocked (Lot))
import Rea.Balance qualified as Stocked (Stocked (Kind))
import Rea.Calendar (dayOf, startOf)
import Rea.Exchange (known)
import Rea.Name (configured, display)
import Rea.Past (asOf)
import Rea.Problem (Problem, describe)
import Rea.State (State (..))
import Scope (Scope (Anything, HasType))
import Type (Type (..))
import Typed.Type qualified as TType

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
kindType = \case
    Resource -> resourceKind
    Event -> eventKind
    Agent -> agentKind
    Commitment -> commitmentKind
    Contract -> TType TType.Contract
    Process -> processKind
    Group -> TType TType.Group
    ResourceType -> resourceTypeKind
    EventType -> HType HType.EventType
    AgentType -> HType HType.AgentType
    CommitmentType -> HType HType.CommitmentType
    ContractType -> HType HType.ContractType
    ProcessType -> HType HType.ProcessType
    GroupType -> HType HType.GroupType

agentKind, contractKind, resourceKind, resourceTypeKind, eventKind, commitmentKind, processKind :: Type
agentKind = TType TType.Agent
contractKind = TType TType.Contract
resourceKind = TType TType.Resource
resourceTypeKind = HType HType.ResourceType
eventKind = TType TType.Event
commitmentKind = TType TType.Commitment
processKind = TType TType.Process

-- | An item as an answer names it: its identifier, and the name the configuration gives it.
data Ref = Ref
    { id :: UUID
    , name :: Text
    }
    deriving stock (Generic, Eq, Show)
    deriving (ToJSON, ToSchema) via Closed Ref

-- | An item of a kind, with its name, or its identifier as its name when it has none.
ref :: State -> Type -> UUID -> Ref
ref s kind u = Ref{id = u, name = display s SmallcardZone kind u}

-- | The resource of what is stocked, when it is one followed on its own.
lotOf :: State -> Stocked -> Maybe Ref
lotOf s = \case
    Lot resource _ -> Just (ref s resourceKind resource)
    Stocked.Kind _ -> Nothing

{- | The facts that name an item: the identifier its kind shows on a small
card. When the journal says nothing yet of how that kind is shown, nor of how
anything is, the first item to be named sets it up: an identifier called
"Name". A display someone
configured is never replaced: one that shows a single identifier names the
item by it, and one made of several parts is beyond a single name.
-}
naming :: State -> Type -> UUID -> Text -> Either Refusal [Payload]
naming s kind u name = case configured s SmallcardZone kind u of
    Nothing -> Right (typed "Name" <> [Configured (ZoneDisplay SmallcardZone [Zone.IdentifierName "Name"] (HasType kind)), called "Name"])
    Just [Zone.IdentifierName displayed] -> Right (typed displayed <> [called displayed])
    Just _ -> Left (Unprocessable "This journal shows the items of this kind by several parts, and this operation gives one name only. Write the item with write_facts, with the identifiers its display shows.")
  where
    called identifier = AddedIdentifier (Identifier kind u identifier [Ident.Free name])
    typed identifier = [AddedIdentifierType (IdentifierType identifier [Ident.Free ""] (HasType kind) True True) | not (any (\t -> t.name == identifier && t.scope `elem` [HasType kind, Anything]) (Map.elems s.identifierTypes))]

-- | A fact that adds an item, followed by the facts that name it.
namedBy :: Payload -> Either Refusal [Payload] -> Either Refusal [Payload]
namedBy fact = fmap (fact :)

{- | A number of an input, kept exactly as it is written. One written with an
exponent beyond thirty is refused: no quantity is that large or that fine, and
spelling it out would take all the memory there is.
-}
newtype Quantity = Quantity Scientific
    deriving stock (Eq, Show)
    deriving newtype (ToSchema)

instance FromJSON Quantity where
    parseJSON = withScientific "a number" $ \n ->
        if abs (base10Exponent (normalize n)) > 30
            then fail "this number is out of the range of quantities: write it with fewer than thirty zeros"
            else pure (Quantity n)

exact :: Quantity -> Rational
exact (Quantity n) = toRational n

-- | A number computed by the engine as a number of an input, when it is written exactly with twelve decimal places.
exactly :: Rational -> Maybe Quantity
exactly x = Quantity (shown x) <$ guard (toRational (shown x) == x)

-- | A number of an input as the quantity of a commitment or an event.
constant :: Quantity -> Expression
constant = Leaf . Constant . written

{- | The quantity of a type that computes none: a number each promise or each
event has to give, and the field the studio shows to enter it. No list of
factors makes this expression, so a commitment type that computes a quantity,
were it the number 1, is never taken for a type that does not.
-}
asked :: Expression
asked = Leaf (Variable "Quantity" "")

-- | A number of an input as the journal writes it: an integer, or a decimal with no exponent.
written :: Quantity -> Text
written (Quantity n) = T.pack (either (const fixed) show (floatingOrInteger n :: Either Double Integer))
  where
    fixed = formatScientific Scientific.Fixed Nothing n

{- | A quantity as an answer gives it: to twelve decimal places, which is
exact for everything but a share such as a third.
-}
shown :: Rational -> Scientific
shown x = normalize (scientific (round (x * 10 ^ (12 :: Int))) (-12))

-- | The instant a day starts, which is when a fact dated by its day alone is said to happen.
instant :: Day -> POSIXTime
instant = startOf

-- | The day a request arrived.
today :: Context -> Day
today = dayOf . arrivedAt

-- | The state as it was at the end of a day, or as it is now when no day is asked for.
seenOn :: Maybe Day -> State -> State
seenOn day s = maybe s (`asOf` s) day

-- | The flow of a resource, or of a resource type when the identifier is one.
flowOf :: State -> UUID -> Either Refusal Flow
flowOf s u = case (Map.lookup u s.resources, Map.lookup u s.resourceTypes) of
    (Just resource, _) -> Right (ResourceFlow resource)
    (Nothing, Just resourceType) -> Right (ResourceTypeFlow resourceType)
    (Nothing, Nothing) -> Left (NotFound ("No resource and no resource type has the identifier " <> UUID.toText u <> "."))

-- | What a map holds under an identifier, or a refusal naming what was looked for.
found :: Text -> Map UUID a -> UUID -> Either Refusal a
found what held u = maybe (Left (NotFound ("No " <> what <> " has the identifier " <> UUID.toText u <> "."))) Right (Map.lookup u held)

-- | Say so when the journal holds no item of that kind under that identifier.
present :: State -> Type -> UUID -> Either Refusal ()
present s kind u = first (NotFound . describe) (known s kind u)

unprocessable :: Problem -> Refusal
unprocessable = Unprocessable . describe

-- | The problems of a view, as sentences.
told :: [Problem] -> [Text]
told = map describe
