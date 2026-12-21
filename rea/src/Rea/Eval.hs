{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The exact value of an expression: the port of the studio's
@Expression/Eval.elm@ and of the number handling of
@Expression/Rational.elm@.
-}
module Rea.Eval (
    EvalError (..),
    eval,
    heldOn,
    Figure (..),
    figuresOf,
    describe,
    number,
    fraction,
    decimal,
    roundedTo,
    everyKind,
) where

import Commitment.Commitment qualified as Commitment
import CommitmentType.CommitmentType qualified as CommitmentType
import Control.Applicative (asum)
import Data.Map.Strict qualified as Map
import Data.Maybe (maybeToList)
import Data.Ratio (denominator, numerator, (%))
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Read qualified as Read
import Data.Time.Calendar (Day, addDays, diffDays)
import Data.Time.Format.ISO8601 (iso8601ParseM)
import Data.UUID (UUID)
import Event.Event qualified as Event
import EventType.EventType qualified as EventType
import Expression (Expression (..))
import Expression.Binary qualified as B
import Expression.Deeplink (DeepLink (..))
import Expression.HardLink
import Expression.Observable (Observable (..))
import Expression.Unary qualified as U
import Expression.ValueSelection (ValueSelection (..))
import Flow (Flow (..))
import Numeric (floatToDigits)
import Rea.Calendar (dayOf, startOf)
import Rea.Hierarchy (groupsOn, parentOf, userTypeOf)
import Rea.Scope (kindOf, member)
import Rea.State (FieldKey (..), State (..), ValueKey (..))
import Resource.Resource qualified as Resource
import Scope (Scope)
import Type (Type (..))
import Typed.Type qualified as TType
import Value.Value qualified as Value

-- | Why an expression has no value.
data EvalError
    = -- | a value was to be picked and none was
      Undefined
    | -- | the value picked, named here, is no longer in the state
      ValueGone Text
    | -- | the value picked, named here, holds from a later day only
      NotYet Text
    | -- | what was typed is not a number
      NotANumber Text
    | -- | a link leads to no value
      NoResult
    | -- | a link leads to more than one value
      SeveralResults
    | -- | the choice, named here, was not made
      NoChoice Text
    | DivisionByZero
    | -- | a quantity is rounded to a step that is not above zero
      NoStep
    | -- | the value, named here, needs its own result
      Circular Text
    deriving (Eq, Show)

describe :: EvalError -> Text
describe = \case
    Undefined -> "No value was chosen."
    ValueGone name -> "The value \"" <> name <> "\" does not exist anymore."
    NotYet name -> "The value \"" <> name <> "\" does not hold yet on that day."
    NotANumber input -> "\"" <> input <> "\" is not a number. It should look like an integer, a decimal, a fraction or a percentage."
    NoResult -> "The link leads to no value."
    SeveralResults -> "The link leads to several values."
    NoChoice name -> "No choice was made for \"" <> name <> "\"."
    DivisionByZero -> "The expression divides by zero."
    NoStep -> "The expression rounds to a step that is not above zero."
    Circular name -> "The value \"" <> name <> "\" depends on itself."

{- | The value of an expression for an item, on a day: the links of the
expression start from that item, also inside the values the expression
refers to. Each value read is the one that holds on that day, and each
group walked through is one the item is in on that day.
-}
eval :: State -> Day -> UUID -> Expression -> Either EvalError Rational
eval s day context = go Set.empty
  where
    go :: Set FieldKey -> Expression -> Either EvalError Rational
    go path = \case
        Leaf obs -> observe path obs
        Unary op e -> go path e >>= unary op
        Binary op a b -> binary op (go path a) (go path b)
    observe path = \case
        Constant input -> typed input
        Variable _ input -> typed input
        ObsValue selection -> case selection of
            UndefinedValue -> Left Undefined
            SelectedValue what for name -> maybe (Left (missing (FieldKey what for name) name)) (stored path) (heldOn day s (FieldKey what for name))
        ObsLink link -> case endpoints s day link [context] of
            [v] -> stored path v
            [] -> Left NoResult
            _ : _ : _ -> Left SeveralResults
    missing field name = if any (\(ValueKey written _) -> written == field) (Map.keys s.values) then NotYet name else ValueGone name
    -- the path holds the values being computed, so that one needing itself is an error and not an endless walk
    stored path v
        | key `Set.member` path = Left (Circular v.name)
        | otherwise = go (Set.insert key path) v.expr
      where
        key = FieldKey v.what v.for v.name
    typed input = maybe (Left (NotANumber input)) Right (number input)

unary :: U.Operator -> Rational -> Either EvalError Rational
unary = \case
    U.Neg -> Right . negate
    U.Inv -> \r -> if r == 0 then Left DivisionByZero else Right (recip r)
    U.Round to way -> maybe (Left NoStep) Right . roundedTo way to

{- | A quantity brought to a multiple of a step. To the nearest one, a half
goes away from zero: 202.50 is 203 to a step of 1, and -202.50 is -203. Up is
towards what is greater and down towards what is lesser: -202.50 up is -202.
Nothing is rounded to a step of zero or less.
-}
roundedTo :: U.Way -> Rational -> Rational -> Maybe Rational
roundedTo way to quantity
    | to <= 0 = Nothing
    | otherwise = Just (fromInteger (steps (quantity / to)) * to)
  where
    steps = case way of
        U.Nearest -> halfAway
        U.Up -> ceiling
        U.Down -> floor
    halfAway :: Rational -> Integer
    halfAway x = truncate (signum x) * floor (abs x + 1 / 2)

{- | With two failures, the first one is reported, except for @Otherwise@
which reports the second. @Otherwise@ does not fall back from a value that
needs its own result: the answer would depend on where the evaluation
started.
-}
binary :: B.Operator -> Either EvalError Rational -> Either EvalError Rational -> Either EvalError Rational
binary = \case
    B.Add -> liftA2 (+)
    B.Multiply -> liftA2 (*)
    B.Or name _ choice -> \a b -> maybe (Left (NoChoice name)) (\first -> if first then a else b) choice
    B.Otherwise -> \a b -> either (\failure -> if loops failure then Left failure else b) Right a

-- | Whether the failure is a value that needs its own result.
loops :: EvalError -> Bool
loops = \case
    Circular _ -> True
    Undefined -> False
    ValueGone _ -> False
    NotYet _ -> False
    NotANumber _ -> False
    NoResult -> False
    SeveralResults -> False
    NoChoice _ -> False
    DivisionByZero -> False
    NoStep -> False

{- | The value that holds on a day under one name of one item: the latest
that holds from that day or before. The values of one name come oldest
first, so it is the one just before the day after.
-}
heldOn :: Day -> State -> FieldKey -> Maybe Value.Value
heldOn day s field = case Map.lookupLT (ValueKey field (startOf (addDays 1 day))) s.values of
    Just (ValueKey found _, v) | found == field -> Just v
    Just _ -> Nothing
    Nothing -> Nothing

-- | What a value says: a number, or a day with the days left to it from the day it is read on (ADR 0038).
data Figure = Amount Rational | OnDay Day Integer
    deriving (Eq, Show)

{- | Every value given to an item, by name then oldest first, each with what
it says. A value written as a day alone, 2027-03-01, says that day, with the
days from the day given to it, below zero once it is past. Any
other is worth a number: on the day it holds from, or on the day given when
it holds from the beginning.
-}
figuresOf :: State -> Day -> UUID -> [(Value.Value, Either EvalError Figure)]
figuresOf s day item = [(v, maybe (Amount <$> eval s (if v.since == 0 then day else dayOf v.since) item v.expr) (\on -> Right (OnDay on (diffDays on day))) (written v.expr)) | v <- Map.elems s.values, v.for == item]
  where
    written = \case
        Leaf (Constant input) -> iso8601ParseM (T.unpack input)
        Leaf (Variable _ input) -> iso8601ParseM (T.unpack input)
        Leaf (ObsValue _) -> Nothing
        Leaf (ObsLink _) -> Nothing
        Unary _ _ -> Nothing
        Binary{} -> Nothing

{- | Every kind an identifier or a value can be filed under. Each is filed
under the kind it was written with, which the studio does not hold to the kind
of its item: to read those of an item, each kind is asked.
-}
everyKind :: [Type]
everyKind = map TType [minBound ..] <> map HType [minBound ..]

-- | The values that hold on a day at the end of a link walked, on that day, from the given items (@dleval@).
endpoints :: State -> Day -> DeepLink -> [UUID] -> [Value.Value]
endpoints s day = \case
    Null -> const []
    Link hardlink next -> endpoints s day next . concatMap (step s day hardlink)
    EndPoint scope name -> \us -> [v | u <- filter (within scope) us, what <- everyKind, v <- maybeToList (heldOn day s (FieldKey what u name))]
  where
    within :: Scope -> UUID -> Bool
    within scope u = maybe False (\t -> member s t u scope) (kindOf scope)

-- | The items one step of a link away from an item, on a day (@step@).
step :: State -> Day -> HardLink -> UUID -> [UUID]
step s day hardlink u = case hardlink of
    ResourceLink l -> case l of
        ResourceGroup -> groups
        ResourceType -> above
    EventLink l -> case l of
        EventProvider -> agent ((.provider) <$> event)
        EventReceiver -> agent ((.receiver) <$> event)
        EventInflow -> resource ((.flow) <$> event)
        EventOutflow -> resource ((.flow) <$> event)
        EventGroup -> groups
        EventType -> above
    AgentLink l -> case l of
        AgentGroup -> groups
        AgentType -> above
    CommitmentLink l -> case l of
        CommitmentProvider -> agent ((.provider) <$> commitment)
        CommitmentReceiver -> agent ((.receiver) <$> commitment)
        CommitmentInflow -> resource ((.flow) <$> commitment)
        CommitmentOutflow -> resource ((.flow) <$> commitment)
        CommitmentGroup -> groups
        CommitmentType -> above
    ContractLink l -> case l of
        ContractGroup -> groups
        ContractType -> above
    ProcessLink l -> case l of
        ProcessGroup -> groups
        ProcessType -> above
    GroupLink l -> case l of
        GroupGroup -> groups
        GroupType -> above
        ParentGroup -> maybeToList (parentOf s u)
    ResourceTypeLink l -> case l of
        ResourceTypeGroup -> groups
        ResourceTypeParent -> above
    EventTypeLink l -> case l of
        EventTypeProvider -> agentsIn ((.providers) <$> Map.lookup u s.eventTypes)
        EventTypeReceiver -> agentsIn ((.receivers) <$> Map.lookup u s.eventTypes)
        -- the studio does not follow the flows of a type yet
        EventTypeInflow -> []
        EventTypeOutflow -> []
        EventTypeGroup -> groups
        EventTypeParent -> above
    AgentTypeLink l -> case l of
        AgentTypeGroup -> groups
        AgentTypeParent -> above
    CommitmentTypeLink l -> case l of
        CommitmentTypeProvider -> agentsIn ((.providers) <$> Map.lookup u s.commitmentTypes)
        CommitmentTypeReceiver -> agentsIn ((.receivers) <$> Map.lookup u s.commitmentTypes)
        -- the studio does not follow the flows of a type yet
        CommitmentTypeInflow -> []
        CommitmentTypeOutflow -> []
        CommitmentTypeGroup -> groups
        CommitmentTypeParent -> above
    ContractTypeLink l -> case l of
        ContractTypeGroup -> groups
        ContractTypeParent -> above
    ProcessTypeLink l -> case l of
        ProcessTypeGroup -> groups
        ProcessTypeParent -> above
    GroupTypeLink l -> case l of
        GroupTypeGroup -> groups
        GroupTypeParent -> above
  where
    groups = groupsOn day s u
    above = maybeToList (userTypeOf s u)
    event = Map.lookup u s.events
    commitment = Map.lookup u s.commitments
    -- the agent, when the state knows it
    agent = filter (`Map.member` s.agents) . maybeToList
    -- the resource that flows, when the state knows it; a resource type is not followed
    resource = \case
        Just (ResourceFlow r) -> filter (`Map.member` s.resources) [r.uuid]
        Just (ResourceTypeFlow _) -> []
        Nothing -> []
    agentsIn = maybe [] (\scope -> filter (\a -> member s (TType TType.Agent) a scope) (Map.keys s.agents))

{- | The number a text spells: an integer, a fraction @n/d@, a decimal with
a point or a comma, or a percentage (@Rational.fromString@).
-}
number :: Text -> Maybe Rational
number t = asum [fromInteger <$> int t, slashed t, pointed "." t, pointed "," t, percent t]

-- | An optional sign, then digits and nothing else, as @String.toInt@ reads it.
int :: Text -> Maybe Integer
int t = case Read.signed Read.decimal t of
    Right (n, rest) | T.null rest -> Just n
    Right _ -> Nothing
    Left _ -> Nothing

slashed :: Text -> Maybe Rational
slashed t = case T.splitOn "/" t of
    [] -> Nothing
    top : bottom -> do
        n <- int top
        d <- int (T.intercalate "/" bottom)
        if d == 0 then Nothing else Just (n % d)

-- | A decimal: its digits without the separator, over ten to the count of those after it.
pointed :: Text -> Text -> Maybe Rational
pointed separator t = case T.splitOn separator t of
    [] -> Nothing
    [whole] -> fromInteger <$> int whole
    [whole, part] -> (% (10 ^ T.length part)) <$> int (whole <> part)
    _ : _ : _ : _ -> Nothing

percent :: Text -> Maybe Rational
percent t = case T.unsnoc t of
    Just (figure, '%') -> (/ 100) <$> asum [fromInteger <$> int figure, pointed "." figure, pointed "," figure]
    Just _ -> Nothing
    Nothing -> Nothing

-- | A number as a fraction, or as an integer when it is one (@Rational.toString@).
fraction :: Rational -> Text
fraction r
    | denominator r == 1 = shown (numerator r)
    | otherwise = shown (numerator r) <> "/" <> shown (denominator r)

{- | A number in decimal notation, the way JavaScript writes a float, which
is what the studio shows (@Rational.toFloatString@).
-}
decimal :: Rational -> Text
decimal r
    | x == 0 = "0"
    | x < 0 = "-" <> positive (negate x)
    | otherwise = positive x
  where
    x = fromRational r :: Double

positive :: Double -> Text
positive x
    | isInfinite x = "Infinity"
    | count <= point && point <= 21 = digits <> zeros (point - count)
    | 0 < point && point <= 21 = T.take point digits <> "." <> T.drop point digits
    | -6 < point && point <= 0 = "0." <> zeros (negate point) <> digits
    | count == 1 = digits <> power
    | otherwise = T.take 1 digits <> "." <> T.drop 1 digits <> power
  where
    -- the shortest digits that read back as x, and where the decimal point falls among them
    (ds, point) = floatToDigits 10 x
    digits = T.concat (map shown ds)
    count = length ds
    zeros n = T.replicate n "0"
    power = "e" <> (if point > 0 then "+" else "-") <> shown (abs (point - 1))

shown :: (Show a) => a -> Text
shown = T.pack . show
