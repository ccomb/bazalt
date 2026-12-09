# 0028. A figure holds from a day

Date: 2026-12-09. Status: proposed.

## Context

An association computes each fee from figures it keeps on groups: the index
600 of a step times the rate 0.4 of full time makes a fee of 240 € for
2026. Its general meeting then votes a rate of 0.5 for 2027.

A figure was one number per name and per item. Setting it again replaced
it, and every quantity computed from it changed, those already agreed
included. With the rate at 0.5, the fee of 2026 became 300 €, and a member
who had paid her 240 € in full was shown with 60 € left to pay. Nothing let
the association say "from 1 January 2027".

Two other numbers that change with time already say when they hold from:
an equivalence, which is the rate observed on a day
([ADR 0008](0008-currency-as-resource-type.md)), and a term of a contract
type, such as a tax rate
([ADR 0023](0023-terms-create-commitments.md)). A figure was the third, and
the only one without a day.

Writing the number 240 in the commitment when it is agreed would also
keep it from changing. But the fee is written once, as a formula on the
type of the commitment, so that nobody types a fee. And a rate entered
wrong must still be corrected in one place, with every fee following.

## Decision

A figure carries the instant it holds from. Several figures of one name on
one item are told apart by that instant, and each holds until the next
one.

A quantity is computed with the figures that hold on a day: the day a
commitment was agreed, the day an event occurred.

For the rate of full time, 0.4 from the beginning and 0.5 from
1 January 2027:

- the fees agreed on 5 January 2026 stay 240 €, 180 € and 120 €;
- the fee agreed on 5 January 2027 with the member of step 7 is 300 €;
- the answer is the same whichever of the two rates was written first.

A figure set with no day holds from the beginning. Setting it again that
way corrects it, and what was agreed with it follows: with the rate of 2026
corrected to 0.45, the fees of 2026 become 270 € and 202.50 €, and the
fee of 2027 stays 300 €. A figure that holds from a day is corrected by
naming that day again.

## Consequences

- The day that counts is the one the commitment was agreed on, not the one
  it falls due. A fee agreed in December for the year after reads the
  figures of December.
- A commitment agreed before any figure of a name holds has no quantity.
  Nothing refuses it when it is agreed, and the views report it as a
  problem.
- A figure has no end of its own: the next one ends it.
- A figure set from a wrong day cannot be taken back. Setting the earlier
  number again from that day repairs what is computed, but that figure
  stays: a later correction of the earlier one, made with no day, stops at
  it. Taking a figure back needs a fact of its own, which does not exist
  yet.
- A view asked about a past day still reads a corrected figure as
  corrected: a correction says the figure was never the other number.
- Which group an item is in still has no day. A member who moves to
  another step changes the fees already agreed. Group links that hold from
  a day come next.
- The studio keeps one figure per name and per item, the one that holds
  from the latest instant, and computes with it whatever the day. A
  commitment entered there is written as agreed on the day it is due.
- The JSON of a value changes: journals written before cannot be read any
  more.
