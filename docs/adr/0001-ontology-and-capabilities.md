# 0001. A shared ontology and optional capabilities

Date: 2026-11-04. Status: accepted, amended by
[ADR 0017](0017-views-in-the-gateway.md): balances are computed by a
library, not by a capability, and by
[ADR 0034](0034-a-table-is-configuration-over-a-view.md): what a client
only reads is shown by one service for every client, which keeps no
journal, and by [ADR 0039](0039-one-service-to-read-check-and-enter.md):
a client also enters its facts there, unless it must do so offline.

## Context

An engine that piles up every feature ends up too big. Modelyz chose the
opposite from the start (the "RECAP for ident", "store" and "Scenario
offline" parts): each technical capability is a separate service, plugged
in when a solution needs it.

Some uses also require working offline.

## Decision

**The ontology** lives in the `message` library. It holds the REA types,
JSON reading and writing, and the conversion of each message to the right
type. It is what keeps a user or an AI agent from doing just anything: a
message that does not respect the ontology cannot be built.

**Each capability is an optional service**, a client of `store`:

- `store` keeps and orchestrates;
- `ident` assigns identifiers (invoice, contract or quote numbers);
- `dumb` is the default service, which marks as processed the messages no
  other capability handles;
- to come: balance computation, rule application, connectors to the
  outside world (exchange rates, accounting).

When it connects, a service announces its role and the messages it
handles. A message goes from `Requested` to `Processed`, or to `Error`
with its reason.

**Each interface is autonomous.** `studio` and any client interface have
their own journal and keep recording offline. They resynchronize on
reconnection. That is when an invoice entered offline gets its number,
assigned by `ident`.

**`studio` is for configuring** and trying out a solution. It is not a
final client interface.

## Consequences

A client solution is the sum of its configuration, the capabilities it
plugs in and its interface. Adding a capability touches neither the
ontology nor the other services.
