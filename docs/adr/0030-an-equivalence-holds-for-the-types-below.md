# 0030. An equivalence holds for the types below

Date: 2026-12-09. Status: proposed.

## Context

A fruit importer stores purées on pallets of 900 kg, whatever the fruit.
An equivalence ties two resource types
([ADR 0008](0008-currency-as-resource-type.md)), so "1 pallet is 900 kg"
had to be said once for the alphonso purée, once for the kesar purée, and
again for each purée the importer starts to trade. The same went for
"1 kg of a purée is 1 kilo", which splits a freight by weight
([ADR 0025](0025-deal-as-process-and-shared-costs.md)). A purée entered
without them made a storage cost impossible to split until someone found
which equivalence was missing.

Resource types already form a hierarchy, and a scope or a term said of a
type already reaches the types below it.

## Decision

An equivalence said of a resource type holds for the types below it.

With a type "purée" above the purées and "1 pallet is 800 kg of purée":

- 1,600 kg of apricot purée, which has no pallet of its own, are 2 pallets;
- 10,800 kg of alphonso purée, which keeps its own pallet of 900 kg, are
  still 12 pallets: the equivalence said of the nearest types wins, the
  steps up counted alike on both sides, so that pallets to kilos and kilos
  to pallets read the same one;
- apricot purée is still not worth alphonso purée: two types under the same
  one are not equivalent for that;
- an equivalence of the type above that holds from 1 June says nothing on
  31 May.

Two equivalences as near can disagree. With a small pallet under the
pallet, and "1 small pallet is 700 kg of purée" beside "1 pallet is 900 kg
of alphonso", a small pallet of alphonso is one step from each. Nothing
says which it follows: the conversion is reported as ambiguous, both ways,
until an equivalence is said between the small pallet and the alphonso
themselves. Saying one of the two again from a later day changes nothing
to that: a later day replaces the equivalence between the same two types,
it does not make it win over another pair.

## Consequences

- A catalogue price or a physical equivalence is said once, on the type
  that gathers what it is true of.
- A type must not be put under another whose equivalences are false for
  it: a juice counted in litres does not go under a purée counted in kilos.
- From the day its own equivalence with another type holds, a type no
  longer reads the one above, even when the one above is more recent.
  Before that day it still reads it.
- A conversion that works becomes ambiguous the day an equivalence is said
  between another pair of types as near and gives another answer. It is
  reported, and settled by saying the equivalence between the two types
  themselves.
- Equivalences are still not chained: dollars to euros and euros to francs
  do not give dollars to francs.
