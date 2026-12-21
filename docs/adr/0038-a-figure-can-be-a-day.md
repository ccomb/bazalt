# 0038. A figure can be a day

Date: 2026-12-21. Status: accepted.

## Context

A lot of mango purée is best before 28 February 2027. A workbook keeps
that day in a column of the lot and shows the days left.

A value of an item was a number only. The day was said sideways: a figure
"past its best-before day" worth 1 from 1 March 2027, whose day was read
as the `since` of its first row at 1. It worked, and it cost: a day
entered too early took two steps to correct (0 from the wrong day, then 1
from the right one), the day to enter was the day after the one printed
on the label, and the days left were left to whoever read.

## Decision

A value written as a day alone, `2027-02-28`, says that day.

- `set_figure` takes `day` in place of `value`. Setting it again
  corrects it, in one step.
- `figures` gives such a row its `day` and `days_left`, the days from
  today to that day, below zero once it is past, and no `value`.
- A day is not a number. A formula that reads it, or a cost split by it,
  is refused with "is not a number", as for any text that is none.
  So `set_figure` refuses a day under a name that holds a number on the
  item, which formulas may read, and a number under a name that holds a
  day.

Nothing changes in the types of `message` nor in the JSON of the journal.
A value already holds what was typed, as text, and what reads it decides
what it says: a number for a formula, a day for `Rea.Eval.figuresOf`. A
new kind of value was weighed and would have changed the format of the
journal for the same result.

## Consequences

- No formula computes with a day: "30 days after the day of loading", or
  the lots with fewer than 30 days left, are still read from `figures`
  by whoever asks. An expression that reads the day it is evaluated for
  would be the next step, with its own decision.
- No table shows a day: the view `figures` has no table
  ([ADR 0034](0034-a-table-is-configuration-over-a-view.md)).
- The studio evaluates every value as a number: it shows a figure that
  is a day as text that is not a number.
