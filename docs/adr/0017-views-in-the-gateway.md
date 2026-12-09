# 0017. Views are computed in the gateway, by a shared pure library

Date: 2026-12-09. Status: accepted. Amends [ADR 0014](0014-external-data-and-views.md).

## Context

ADR 0014 gives balances, available stock, open claims and the schedule per
currency to a balance capability "which keeps its own state". A capability
is a client of `store`: everything it receives and answers is a message,
and every message is written to the journal.

A question is not a fact. "What is the stock of lot 42 on 6 October?" must
not leave a line in the journal, and its answer even less. If views lived
in a capability, either questions would be journalled, or a second channel
would have to be invented between the gateway and that capability.

Until now the journal was folded into an REA state only in the browser.
The Haskell services only routed messages.

## Decision

The REA state and everything computed from it live in a pure Haskell
library, `rea`: folding the journal into a state, evaluating scopes and
formulas, checking a fact against the state, and computing the views
(balances, follow-up of commitments, schedule, treasury, summary of a
process, tax position).

The gateway keeps its own copy of the journal, like every interface
([ADR 0001](0001-ontology-and-capabilities.md)), folds it with this
library and answers questions from it. No question and no answer goes
through `store`.

A view is always asked for a date, and, where a direction matters, for the
agent who looks ([ADR 0015](0015-flow-direction-depends-on-viewer.md)).

## Consequences

One implementation of each computation, used by the gateway and by the
rules capability ([ADR 0018](0018-rules-capability.md)), and tested
without any network by replaying invented journals
([ADR 0009](0009-tests-from-invented-cases.md)).

What ADR 0014 says of views still holds: an interface redoes no business
computation, and a view that cannot be computed is reported, never
replaced by zero.

Rebuilding the state by replaying the whole journal at start-up is enough
for now. A separate balance service becomes worth it the day one journal
is too big to replay in a gateway: it will reuse the same library.
