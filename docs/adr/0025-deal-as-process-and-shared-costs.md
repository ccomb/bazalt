# 0025. A deal is a process, and a shared cost is split between processes

Date: 2026-12-09. Status: proposed.

## Context

An importer follows each purchase as a "deal": the lot bought, what it
cost to bring and to keep, and the sales made from it. He wants the cost
per kg and the margin of each deal.

Some costs belong to one deal. Others are shared. The sea freight of a
container, 2,000 €, covers two lots of 18,000 kg and 2,000 kg. The
warehouse keeper invoices storage per pallet and per week on a weekly
count (23 pallets at 4 € on the first Monday of May, 18 on the next), and
insurance on the highest count of the month. Its invoice names no lot.

The book models transport and storage as conversions: the service is
bought, then consumed while the goods are "modified", so that "at least
their cost attribute will increase" (p. 285). It gives no way to split one
cost between several resources: "various estimation methods are used"
(p. 75).

The ontology already has what is needed. A *process* is a set of pieces of
events: a reconciliation assigns a quantity of an event to a process.

## Decision

A deal is a process, of a type the configuration defines. The purchase,
the sales and the costs are reconciled with it, each for its quantity.

A cost is a service received, with what is owed in return for it: a pair
of commitments and the event that fulfils one of them, which gives the
event its value ([ADR 0022](0022-clauses-and-fulfilment.md)). A shared
cost is reconciled with several processes, each for its share. The engine offers
an operation that computes these shares and writes the reconciliations,
from a key chosen by the caller:

- the quantity of each process's lots that an agent has under control at
  a date ([ADR 0021](0021-rights-and-control.md)): the weight a carrier
  took on board, the pallets a warehouse keeper holds;
- or a figure each lot carries on that date
  ([ADR 0028](0028-a-figure-holds-from-a-day.md)): what a warehouse keeper
  counted on its statement of the week. The statement is what the keeper
  invoices on, and it need not be what the events say it holds: entered as
  movements of the goods, it would make custody follow the invoice. Such a
  split reads no event;
- the highest such quantity over a period, for a cost invoiced on a peak;
- expressed in a resource type the caller names (kg, pallet), through the
  equivalences between resource types, rounded up per lot if asked (a
  started pallet is a pallet);
- kept, when the caller says so, to the lots of a group on the day
  counted: the lots of one container for its freight, where the carrier
  has those of other containers on board the same day.

A lot the agent has under control, that the key keeps and that no process
took refuses the split: it would otherwise bear none of the cost.

The summary of a process is a view, for an agent and in a currency: what
came in and went out, the value of each piece, the cost per unit of what
was bought, and the margin on what was sold.

Example: the freight above is split 1,800 € and 200 € by weight. The first
week of storage, 92 €, is split 80 € and 12 € between 20 and 3 pallets.

## Consequences

An invoice is taken as it is: one exchange per line, each split by the key
its line follows.

The journal keeps the split that was made, which a person can read and
correct, by cancelling a reconciliation and making another. A split is an
action, like matching a payment with an invoice: it is not redone by
itself when a stock movement is corrected afterwards. This is where it
differs from the commitments created by terms
([ADR 0023](0023-terms-create-commitments.md)), which are recomputed.

Carrying a default key on the process type, so that shares follow the
facts at each replay, is the next step if cases ask for it. So is the
conversion as the book draws it, with its consume and produce events.
