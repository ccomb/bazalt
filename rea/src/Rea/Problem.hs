{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

{- | What keeps a view from giving a figure. A view names it and goes on
with the rest: it never counts the missing figure as zero.
-}
module Rea.Problem (
    Problem (..),
    describe,
) where

import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Calendar (Day)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Rea.Eval (EvalError)
import Rea.Eval qualified as Eval
import Type (Type)

data Problem
    = -- | a fact names an item of that kind that is not in the journal
      Missing Type UUID
    | -- | the quantity of that item cannot be computed
      NoQuantity UUID EvalError
    | -- | nothing is promised in return for that commitment, so it has no value
      NoReturn UUID
    | -- | several commitments are given in return for that one
      SeveralReturns UUID
    | -- | that commitment promises nothing, so a part of it has no value
      PromisesNothing UUID
    | -- | that commitment is made within itself, directly or not
      WithinItself UUID
    | -- | a table keeps its rows by an item, a type or a group the journal does not hold
      KeptByNothing UUID
    | -- | a table that is asked with a value given at reading is read without one
      ReadWithNothing
    | -- | a table that takes no value at reading is read with one
      ReadWithTooMuch
    | -- | the rows of a table open a table that is gone, or that no longer follows the contract given at reading
      OpensNothing UUID
    | -- | that term rounds to a step that is not above zero
      NoRoundingStep UUID
    | -- | nothing says what the first resource type is worth in the second on that day
      NoEquivalence UUID UUID Day
    | -- | types above the first and the second resource types say, as near to them, two different things about what one is worth in the other on that day
      AmbiguousEquivalence UUID UUID Day
    | -- | its terms and the commitments made within it take that much more than this commitment promises
      Overdrawn UUID Rational
    | -- | that much more was fulfilled than this commitment promises
      Overfulfilled UUID Rational
    | -- | that event fulfils no commitment, so nothing says what it is worth
      NoValue UUID
    | -- | that event moved the first quantity and fulfils commitments for the second, so nothing says what it is worth as a whole
      NotWhollyAssigned UUID Rational Rational
    | -- | that event moved nothing, so a part of it has no meaning
      MovedNothing UUID
    | -- | that resource is taken by several processes, so nothing says how much of it each one holds
      SharedLot UUID
    | -- | that agent held nothing of any process on that day, so there is nothing to split a cost by
      NothingHeld UUID Day
    | -- | a cost is split among the lots of something the journal does not hold
      AmongNothing UUID
    | -- | that agent held that lot on that day, and no process took it: it would be left out of the split of a cost
      HeldInNoProcess UUID UUID Day
    | -- | that agent held nothing of any process among the lots a cost is split among, on that day
      NothingAmong UUID UUID Day
    | -- | no lot of any process carried the figure of that name on that day, among what the cost is split among when something is
      NothingCounted Text (Maybe UUID) Day
    | -- | that lot carried the figure of that name on that day, and no process took it: it would be left out of the split of a cost
      CountedInNoProcess Text UUID Day
    | -- | the figure of that name that this lot carries cannot be computed, so a cost cannot be split by it
      NoFigure Text UUID EvalError
    | -- | that event type does not hand rights over, so no table says which type below it an event is of
      ClassOfNoSale UUID
    | -- | what is handed over is no lot, so nobody keeps it and no table says which event type hands it over
      ClassOfNoLot UUID
    | -- | nobody held that lot at the end of the day before that one, so no table says which event type hands it over
      KeptByNoOne UUID Day
    | -- | that row of a table fits what is handed over, and holds no event type below that one, or several
      RowWithoutClass UUID UUID
    | -- | no row of that table names together that lot, that receiver and those keepers of the lot, on that day
      NoRowFits UUID UUID UUID [UUID] Day
    | -- | rows of that table that name that lot as closely give these event types
      SeveralRowsFit UUID UUID [UUID]
    deriving (Eq, Show)

describe :: Problem -> Text
describe = \case
    Missing kind u -> "The " <> T.pack (show kind) <> " " <> UUID.toText u <> " is named by a fact but is not in the journal."
    NoQuantity u why -> "The quantity of " <> UUID.toText u <> " cannot be computed. " <> Eval.describe why
    NoReturn u -> "Nothing is promised in return for the commitment " <> UUID.toText u <> ", so it has no value."
    SeveralReturns u -> "Several commitments are given in return for the commitment " <> UUID.toText u <> "."
    PromisesNothing u -> "The commitment " <> UUID.toText u <> " promises a quantity of zero, so a part of it has no value."
    WithinItself u -> "The commitment " <> UUID.toText u <> " is made within itself."
    KeptByNothing u -> "The table keeps its rows by " <> UUID.toText u <> ", which is not in the journal: no row can be kept."
    ReadWithNothing -> "The table is read with a value given at reading, a contract for example, and none is given."
    ReadWithTooMuch -> "The table takes no value at reading, and one is given."
    OpensNothing u -> "The rows of the table open the table " <> UUID.toText u <> ", which is not in the journal or does not follow the contract given when it is read: no row opens it."
    NoRoundingStep u -> "The term " <> UUID.toText u <> " rounds to a step that is not above zero."
    NoEquivalence a b day -> "Nothing says what " <> UUID.toText a <> " is worth in " <> UUID.toText b <> " on " <> T.pack (show day) <> "."
    AmbiguousEquivalence a b day -> "Two equivalences said of types above them, and as near to them, give two answers to what " <> UUID.toText a <> " is worth in " <> UUID.toText b <> " on " <> T.pack (show day) <> ": define the equivalence between these two types themselves."
    Overdrawn u by -> "The terms of the commitment " <> UUID.toText u <> " and the commitments made within it take " <> Eval.decimal by <> " more than it promises."
    Overfulfilled u by -> "The commitment " <> UUID.toText u <> " is fulfilled " <> Eval.decimal by <> " beyond what it promises."
    NoValue u -> "The event " <> UUID.toText u <> " fulfils no commitment, so nothing says what it is worth."
    NotWhollyAssigned u whole assigned -> "The event " <> UUID.toText u <> " moved " <> Eval.decimal whole <> " and fulfils commitments for " <> Eval.decimal assigned <> ", so nothing says what it is worth as a whole."
    MovedNothing u -> "The event " <> UUID.toText u <> " moved a quantity of zero, so a part of it has no meaning."
    SharedLot u -> "The resource " <> UUID.toText u <> " is taken by several processes, so nothing says how much of it each one holds: a cost cannot be split by it."
    AmongNothing u -> "The cost is split among the lots within " <> UUID.toText u <> ", which is not in the journal: no lot can be kept."
    HeldInNoProcess holder u day -> "The agent " <> UUID.toText holder <> " held the resource " <> UUID.toText u <> " on " <> T.pack (show day) <> ", and no process took it: the split would leave it out and it would bear none of the cost. Take its purchase back and record it again for its process, or keep the split to lots it is not one of."
    NothingAmong holder u day -> "The agent " <> UUID.toText holder <> " held nothing of any process among the lots within " <> UUID.toText u <> " on " <> T.pack (show day) <> ", so there is nothing to split by: check what the lots are within on that day."
    NothingCounted name among day -> "No lot of any process" <> maybe "" (\u -> " among " <> UUID.toText u) among <> " carried a figure \"" <> name <> "\" above zero on " <> T.pack (show day) <> ", so there is nothing to split by."
    CountedInNoProcess name u day -> "The resource " <> UUID.toText u <> " carried the figure \"" <> name <> "\" on " <> T.pack (show day) <> ", and no process took it: the split would leave it out and it would bear none of the cost. Set its figure to 0 if it was not counted, record its purchase for a process, or keep the split to lots it is not one of."
    NoFigure name u why -> "The figure \"" <> name <> "\" of the item " <> UUID.toText u <> " cannot be computed. " <> Eval.describe why
    ClassOfNoSale u -> "The event type " <> UUID.toText u <> " does not hand rights over to the one who receives: only a sale has its event type found in a table. Give the event type itself, without the table."
    ClassOfNoLot u -> "What is handed over is the resource type " <> UUID.toText u <> " and no lot of it, so nobody keeps it and the table cannot be read: name the lot, or give the event type itself, without the table."
    KeptByNoOne u day -> "No keeper held the resource " <> UUID.toText u <> " at the end of the day before " <> T.pack (show day) <> " (a warehouse that holds it without owning it, or the seller itself), so nothing says where it was kept and the table cannot be read: record the event that handed it to its keeper first, or give the event type itself, without the table."
    RowWithoutClass row above -> "The group " <> UUID.toText row <> " fits what is handed over and does not hold exactly one event type below " <> UUID.toText above <> ": put in it the one its events are of."
    NoRowFits table u receiver keepers day -> "No group of the type " <> UUID.toText table <> " names together, on " <> T.pack (show day) <> ", the resource " <> UUID.toText u <> " or a type above it, the receiver " <> UUID.toText receiver <> " and each keeper of the resource the day before (" <> T.intercalate ", " (map UUID.toText keepers) <> "): add the row, or give the event type itself, without the table."
    SeveralRowsFit table u classes -> "Groups of the type " <> UUID.toText table <> " that name the resource " <> UUID.toText u <> " as closely give several event types (" <> T.intercalate ", " (map UUID.toText classes) <> "): correct the rows, or give the event type itself, without the table."
    NothingHeld u day -> "The agent " <> UUID.toText u <> " held nothing of any process on " <> T.pack (show day) <> ", so there is nothing to split by."
