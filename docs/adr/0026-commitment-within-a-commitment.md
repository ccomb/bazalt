# 0026. A commitment can be made within a broader one

Date: 2026-12-09. Status: proposed.

## Context

An importer signs with an ice-cream maker for 9,000 kg of mango purée
over the season, at 2.30 € per kg. The customer then calls 4,500 kg for
6 May, and later 2,700 kg for 20 May. Each call is delivered and invoiced.
The importer wants to know what was promised, what was called, what was
delivered and what is left to call. He wants a warning when a customer has
called three quarters of its volume.

The book is silent on an order that draws on a volume already committed.
Its *Agreement* (p. 106) governs later orders but, unlike this contract,
holds no commitment at all. Its fulfilment links a commitment to events
only.

## Decision

A commitment may name the broader commitment it is made **within**: the
call of 4,500 kg is made within the volume of 9,000 kg. It inherits what
the volume is given in return for, hence its price
([ADR 0022](0022-clauses-and-fulfilment.md)).

The follow-up of the volume then adds one figure, what is **called**: the
sum of the commitments made within it. What is fulfilled on a call counts
for the volume too.

## Consequences

"Left to call" and "left to deliver" are two different figures of the same
view, with no notion of frame contract or call-off order in the engine: a
volume is a commitment, a call is a commitment.

If cases show that calls are better seen as contracts of their own,
governed by an agreement as the book draws it, the link moves from the
commitment to the contract. Nothing else changes.
