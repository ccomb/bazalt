# 0008. A currency is a resource type, not a unit

Date: 2026-11-03. Status: accepted.

## Context

Almost every piece of software treats "€" as a unit, just like "kg". That
is a mistake: euros and kilos have nothing in common. The Modelyz design
notes gradually reach this conclusion.

## Decision

A quantity is a bare number, always referred to a resource type. "1 kg of
potato" reads as the quantity 1 of the resource type "kg of potato".
"100 €" reads as the quantity 100 of the resource type "euro". The engine
has no separate unit system.

Going from one resource type to another (tonne and kg of potato, euro and
dollar, litre and kg of lead) is a link between two resource types. These
links compose, which makes them a category.

## Consequences

Adding quantities of two different types is refused, unless a link exists
between them. Exchanging euros for dollars is an REA exchange between two
resources, and its result comes out of the duality.
