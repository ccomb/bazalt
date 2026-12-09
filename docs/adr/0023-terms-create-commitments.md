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
  event fulfilling a commitment of the contract
  ([ADR 0022](0022-clauses-and-fulfilment.md)), each restricted by a scope
  (the kind of order, the kind of event);
- **when it holds**: from a date, and until another if it was ended. A
  trigger fires the terms that hold on its own date. A rate that changes
  on 1 January is a term ended and another one started: last year's
  schedule is not recomputed with this year's rate;
- **what it does**, one of two things.

A term may **add to the price**: a share of the value of the trigger is
added to what is owed in return for it. A tax invoiced with the goods is
such an addition.

Or a term may **create a commitment**, of a given type:

- *who owes whom*: the provider and the receiver of the new commitment are
  each either the provider of the trigger, its receiver, or a named agent.
  The buyer owes the seller; the seller owes the State;
- *how much*: a share of the value of the trigger, taken with or without
  the additions to the price, and rounded to a given step (the cent). The
  value of a trigger is what is promised in return for it;
- *when it is due*: steps applied in order to the date of the trigger,
  among "so many days later", "the end of the month" and "the next given
  day of the month".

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

Correcting a fact (the quantity loaded) changes the schedule at the next
replay. What was already paid stays attached to its commitment as long as
the trigger keeps its identity.

Two situations need a person, and the engine must make them visible rather
than hide them. The rules capability refuses to remove an event or a
commitment while a commitment it triggered is fulfilled: the payment has
to be detached first ([ADR 0018](0018-rules-capability.md)). And a
correction can leave a commitment fulfilled beyond what it now promises: a
view lists these.

The schedule, and the treasury per day and per currency, are views over
commitments, created or entered, minus what fulfils them. A payment can
also fulfil the commitment the schedule is drawn from: the view then
assigns it to the oldest due date first, as the book's *Reconciliation*
allows (p. 201).

Terms that create a series (a fee paid in five instalments every two
months) or that depend on an observation (a penalty if a delivery is late)
are further blocks, added with the case that needs them (ADR 0013).
