# 0014. External data and computed views are capabilities

Date: 2026-11-04. Status: accepted, amended by
[ADR 0017](0017-views-in-the-gateway.md) on where views are computed.

## Decision

An exchange rate, a laboratory analysis or a climate figure comes in
through a dedicated capability (a connector). It writes dated observation
facts, with their source. A formula reads only observations already in the
journal, so a computation always gives the same result when redone.

Balances (the *Account* pattern), available stock, open claims and the
schedule per currency are computed by a balance capability, which keeps
its own state. An interface displays these views and redoes no business
computation. A view that cannot be computed, for example a balance between
two resource types with no equivalence, is reported, never replaced by
zero.
