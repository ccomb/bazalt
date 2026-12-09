# 0023. The terms of a contract type create commitments, at replay

Date: 2026-12-09. Status: accepted. Applies [ADR 0013](0013-composable-contracts.md).

## Context

"30 % on order, 70 % 45 days after shipment." "30 days, then the 10th of
the month." "5.5 % of tax on each delivery." In each case something
happens (an order is placed, a container is loaded) and a promise follows
from it, whose amount and date come from a rule agreed beforehand.

The book calls these rules *terms*: "Terms are potential commitments that
are instantiated if certain conditions are met" (p. 101). It leaves their
evaluation open. ADR 0013 chose a small set of blocks rather than a free
language.

## Decision

A contract type carries a list of terms. A term is declarative data:

- **what triggers it**: a commitment of the contract being agreed, or an
  event fulfilling a commitment of the contract, each restricted by a
  scope (the kind of order, the kind of event);
- **what it creates**: a commitment of a given type, between the two
  agents of the trigger or towards a named agent;
- **how much**: a share of the value of the trigger, that is of what is
  promised in return ([ADR 0022](0022-clauses-call-offs-fulfilment.md)),
  rounded to a given step (the cent);
- **when it is due**: a number of days after the trigger, then, if asked,
  the next given day of the month.

The commitments created by terms are not written to the journal. They are
computed again at each replay, because the journal records actions, not
their results ([ADR 0007](0007-configuration-in-the-journal.md)). Each has
an identifier computed from the term and its trigger, always the same, so
that a payment can fulfil it by name.

Example: shipment on 20 March of 18,000 kg agreed at 1.20 dollar, under
the terms "30 % on order, 70 % 45 days after shipment". The second term
creates a commitment of 15,120 dollars from the buyer to the producer, due
on 4 May.

## Consequences

Changing a fact (the date of the shipment, the quantity loaded) changes
the schedule at the next replay, with nothing to correct by hand.

The schedule, and the treasury per day and per currency, are views over
commitments, created or entered, minus what fulfils them.

Terms that create a series (a fee paid in five instalments every two
months) or that depend on an observation (a penalty if a delivery is late)
are further blocks, added with the case that needs them (ADR 0013).
