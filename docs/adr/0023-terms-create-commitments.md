# 0023. The terms of a contract type create commitments, at replay

Date: 2026-12-09. Status: accepted. Applies [ADR 0013](0013-composable-contracts.md). Amended by [ADR 0032](0032-a-created-commitment-binds-agents-among-a-scope.md): a term can create nothing for some agents. Amended by [ADR 0033](0033-a-correction-says-the-thing-again-in-its-place.md): a term is corrected in its place.

## Context

"30 % on order, 70 % 45 days after shipment." "30 days, then the 15th of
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
- **what it does**, one of three things.

A term may **add to the price**: a share of the value of the trigger,
rounded to a given step (the cent), is added to what is owed in return for
it. A tax invoiced with the goods is such an addition.

A term may **say when a part of what is owed in return falls due**: a
payment term. Nothing new is promised. The commitment entered in return
for the trigger stays the one that is owed, and the term cuts it into due
dates:

- *how much*: a share of the value of the trigger, taken with or without
  the additions to the price, and rounded to a given step (the cent). The
  value of a trigger is what is promised in return for it;
- *when it is due*: steps applied in order to the date of the trigger,
  among "so many days later", "the end of the month" and "the next given
  day of the month". Days are counted in UTC: the ontology knows no time
  zone yet, and one rule for every reader keeps a due date the same for
  the two parties of an exchange.

Or a term may **create a commitment** of its own, of a given type, when
what is owed is not owed to the other party of the exchange:

- *who owes whom*: the provider and the receiver of the new commitment are
  each either the provider of the trigger, its receiver, or a named agent.
  The seller owes the State;
- *how much* and *when it is due*, as above;
- *in what*: the resource type it is promised in, when it is not that of
  the value. The amount is then converted at the rate of the trigger's day.

The commitments created by terms are not written to the journal. They are
computed again at each replay, because the journal records actions, not
their results ([ADR 0007](0007-configuration-in-the-journal.md)). Each has
an identifier computed from the term and its trigger, always the same, so
that a payment can fulfil it by name. A due date set by a payment term
needs no identifier: a payment fulfils the commitment entered in return.

Whatever part of a commitment its terms give no due date to falls due on
the date entered with the commitment itself. A commitment with no payment
term is thus due on its own date, and so is what remains of one whose
terms only cover a part: the volume of a season that has not been called
yet shows at the date of the volume.

Example of a payment term: shipment on 20 March of 18,000 kg agreed at
1.20 dollar, under the terms "30 % on order, 70 % 45 days after shipment".
The second term makes 15,120 dollars of the price fall due on 4 May.

Example of a created commitment: delivery on 6 May of goods sold for
10,350.00 euros under a tax law of 5.5 %. One term adds 569.25 euros to the
price. Another creates a commitment of 569.25 euros from the seller to the
State, due on 20 June: the end of the month, then twenty days.

## Consequences

Correcting a fact (the quantity loaded) changes the schedule at the next
replay. What was already paid stays attached to its commitment as long as
the trigger keeps its identity.

Two situations need a person, and the engine must make them visible rather
than hide them. The rules capability refuses to remove an event or a
commitment while a commitment it triggered is fulfilled: the payment has
to be taken back first ([ADR 0018](0018-rules-capability.md)). The same
holds for a contract type entered again without a term, with a term
changed or ended earlier, or removed: it is refused while an event fulfils a
commitment that would no longer be created, or that would become another
debt under the same identifier (owed by another agent, to another, or in
another resource type). So is any fact that changes an item, a
type, a contract or an equivalence already in the journal: `Rea.Rules`
holds the cases. What a computed quantity reads is not checked: a value or a
group link corrected afterwards, a group or a group type moved, a group
removed. And a
correction can leave a commitment fulfilled beyond what it now promises: a
view lists these.

The schedule, and the treasury per day and per currency, are views over
commitments, created or entered, minus what fulfils them. A payment
fulfils the commitment entered in return, whatever the number of due dates
its terms cut it into: the view assigns it to the oldest due date first, as
the book's *Reconciliation* allows (p. 201).

Terms that create a series (a fee paid in five instalments every two
months) or that depend on an observation (a penalty if a delivery is late)
are further blocks, added with the case that needs them (ADR 0013).
