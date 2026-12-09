# 0029. An item is in a group from a day

Date: 2026-12-09. Status: proposed. Completes
[ADR 0028](0028-a-figure-holds-from-a-day.md).

## Context

A member of an association is on step 4, whose index of 450 times the rate
of his employment type makes his fee. On 1 March 2027 he moves to step 7,
whose index is 600.

A group link said that an item is in a group, and its removal that it is
not. Neither said from when. Moving the member replaced his step, and every
fee computed from it changed, those of the years before included: a fee of
180 € agreed and paid for 2026 became 240 €, with 60 € left to pay.

Figures now hold from a day (ADR 0028). The step a figure is read on is the
other half of the same computation, and it had no day.

## Decision

A group link carries the instant it holds from, when it puts an item in a
group and when it takes it out. An item is in a group on a day when the
latest link between the two, on that day or before, puts it in.

A quantity is computed with the groups of a day, as with its figures: the
day a commitment was agreed, the day an event occurred.

For the member who moves from step 4 to step 7 on 1 March 2027, with a rate
of 0.4 for 2026 and 0.5 from 2027:

- the fee agreed on 5 January 2026 stays 180 €, and the one agreed on
  5 January 2027 stays 225 €: he was on step 4 on both days;
- the fee agreed on 5 January 2028 is 600 times 0.5, 300 €;
- the answer is the same whenever the move was written.

A link with no day holds from the beginning. Putting an item in a group
that way corrects where it was put that way, and what was agreed follows.

When the type of a group takes one group per item, the gateway writes what
keeps it so on every day: the item leaves, from that day, the group of that
type it is in by then, and it leaves the new one on the day it was already
said to enter another.

## Consequences

- An item taken out of a group with no day is taken out from the
  beginning, and stays in it from a later day it was put in from.
- An item is taken out of a group from a day it is in it: the rules refuse
  the fact otherwise. The studio, which writes links that hold from the
  beginning, is refused when it removes a link that holds from a day.
- A link cannot be taken back, as a figure cannot
  ([ADR 0028](0028-a-figure-holds-from-a-day.md)). A move entered for a
  wrong day is repaired by putting the item again, from that day, in the
  group it was in: taking it out of the new group would leave it in none.
- The name of an item that reads a group, and the checks of the gateway
  that are not about a day, count every link whatever its day.
- A scope does not name a group, so no check of the rules depends on the
  day of a link.
- The studio applies each link as it arrives, whatever its day, and writes
  links that hold from the beginning. Without the rules capability nothing
  refuses what it removes, and a link that holds from a day stays in the
  journal while the studio shows it gone.
- The JSON of a group link changes: journals written before cannot be read
  any more.
