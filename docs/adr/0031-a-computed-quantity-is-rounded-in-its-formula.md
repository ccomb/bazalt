# 0031. A computed quantity is rounded in its formula

Date: 2026-12-10. Status: proposed.

## Context

An association computes each fee from figures: the index 450 of a step
times the rate of full time. With a rate of 0.4 the fee is 180 €. With a
rate of 0.45 it is 202.50 €, and the association counts its fees in whole
euros.

A formula could add, multiply, negate and invert, and nothing else. The
only way to owe 203 € was to type 203 in the commitment, which is what the
formula on the commitment type exists to avoid: nobody types a fee, and a
rate corrected in one place must still move every fee.

A term of a contract type already rounds what it computes to a step, the
cent for a tax ([ADR 0023](0023-terms-create-commitments.md)).

## Decision

Rounding is an operator of the formula, like negating: it brings a
quantity to the nearest multiple of a step, a half going away from zero.
It is the rounding the terms already use.

- To a step of 1, 202.50 € is 203 €, and 202.49 € is 202 €.
- To a step of 0.01, a third of a euro is 0.33 €.
- To a step of 5, 12 is 10.

The operator also says which way it rounds. A members' association whose
fee is "rounded up to the next euro" asks 203 € for 202.01 €: to the
nearest would ask 202 €.

- Up is the multiple above: 202.01 € is 203 €, and 202 € stays 202 €.
- Down is the multiple below: 202.99 € is 202 €.
- Above and below are towards what is greater and what is lesser: -202.50
  up is -202.

A term of a contract type still rounds to the nearest.

A step is above zero. A formula that rounds to a step of zero or less is
not read, and one built otherwise has no value.

Through the gateway, a commitment type that computes its quantity may name
the step that quantity is rounded to, and the way.

## Consequences

- The rounding belongs to the rule: with the rate corrected, each fee is
  computed again, then rounded.
- Where the rounding sits in the formula counts: rounding an index before
  multiplying it is not rounding the fee. The gateway rounds the whole
  quantity; the studio lets the operator be put anywhere, to the unit or
  to the cent.
- A step that changes from a day needs no new operator. Fees counted to
  the cent until 2027 and in whole euros from 2028 are the fee counted in
  steps, rounded to the unit, then counted back: step × round(fee ÷ step),
  with the step a figure that holds from a day
  ([ADR 0028](0028-a-figure-holds-from-a-day.md)). The gateway writes that
  formula when a commitment type names a figure for its step. A figure of
  zero gives no value; one below zero is not refused, and rounds up for
  down.
- A term of a contract type has one way to round, to the nearest: a tax
  rounded up cannot be said yet.
- The way the two other operators on one quantity are written in a message
  changes with this one: a journal that holds a negated or an inverted
  quantity is not read any more.
