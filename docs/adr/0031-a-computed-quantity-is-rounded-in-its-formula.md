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

A step is above zero. A formula that rounds to a step of zero or less is
not read, and one built otherwise has no value.

Through the gateway, a commitment type that computes its quantity may name
the step that quantity is rounded to.

## Consequences

- The rounding belongs to the rule: with the rate corrected, each fee is
  computed again, then rounded.
- Where the rounding sits in the formula counts: rounding an index before
  multiplying it is not rounding the fee. The gateway rounds the whole
  quantity; the studio lets the operator be put anywhere, to the unit or
  to the cent.
- There is one way to round. A rule that always rounds up, or down, cannot
  be said yet.
- The way the two other operators on one quantity are written in a message
  changes with this one: a journal that holds a negated or an inverted
  quantity is not read any more.
