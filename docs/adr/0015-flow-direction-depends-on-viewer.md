# 0015. The direction of a flow depends on who looks at it

Date: 2026-11-04. Status: accepted.

## Context

A classic ERP is kept from the point of view of a single company: its
own. Every movement in it is an inflow or an outflow, every exchange a
sale or a purchase. The same fact, seen by the partner, must then be
entered again in another system, the other way round.

## Decision

Bazalt has no central agent, no "company that owns the ERP". An event
records the agent that provides and the one that receives
(*Participation*), never a direction. "Inflow", "outflow", "sale" or
"purchase" are computed at reading time, relative to the agent who looks.

Example: the delivery of lot 42 from supplier A to customer B is a single
fact. For A, it is a sale and a stock outflow. For B, it is a purchase and
an inflow. For a carrier, it is a service.

This is the "independent view" of REA (McCarthy, ISO/IEC 15944-4), rather
than the single-company view adopted by Hruby's book.

## Consequences

No type in `message` carries an inflow or outflow direction. Such a field
would assume a central company; the direction is derived from `provider`
and `receiver`.

The same facts hold for every agent taking part in them. Without changing
the ontology, this opens an extranet for a partner, facts shared between
the ERPs of two companies doing business together, or a whole supply
chain described in one system. These uses remain to be decided: they touch
on data isolation per client (ADR 0005) and on each agent's rights
(ADR 0012).
