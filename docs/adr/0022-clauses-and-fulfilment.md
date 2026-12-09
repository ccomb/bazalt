# 0022. Clauses of a contract, and their fulfilment

Date: 2026-12-09. Status: accepted.

## Context

An importer orders 18,000 kg of mango purée from a producer for 21,600
dollars. The container is loaded, then the importer pays. He wants to know
what was promised, what was delivered, what each delivery is worth and
what remains.

The ontology had commitments, but nothing tied a commitment to a contract,
to what is given in return for it, or to the event that fulfils it. The
contract was an empty shell.

The book gives the structure (p. 93 to 107). Commitments are the clauses
of a contract. Commitments given in return for each other are linked by
*reciprocity*. An event *fulfils* a commitment, wholly or in part, and one
event can fulfil several commitments. "The price calculation is not part
of REA" (p. 104): the price is what the reciprocal commitment promises.

## Decision

A commitment may say two things about its place in an agreement:

- the **contract** it is a clause of;
- the commitment it is given **in return for**. The two form a pair:
  18,000 kg of purée in return for 21,600 dollars. The agreed price of the
  goods is the ratio of the two quantities, here 1.20 dollar per kg, and it
  is stored nowhere else. It is the price before any tax
  ([ADR 0024](0024-tax-law-as-contract-type.md)).

A commitment also carries the date it was agreed on, besides the date it
is due. Payment terms such as "30 % on order" start from the first.

A new fact, **fulfilled**, links an event to a commitment for a quantity.
It is cancelled by the opposite fact, as a group link is.

From these the follow-up of a commitment is computed, never stored: what
is promised, what is fulfilled, what remains, and the value of each event,
which is the quantity fulfilled times the agreed price.

The parties of a contract are not recorded: they are the providers and
receivers of its clauses.

## Consequences

An event has an agreed value only through the commitment it fulfils. An
event that fulfils none has no value: a view says so, it does not count it
as zero. Whatever has a price is therefore entered as a pair of
commitments and the event that fulfils one of them, even a single line of
a supplier's invoice. An operation of the gateway writes the three at
once ([ADR 0019](0019-one-operation-one-tool-one-route.md)).

The pair "in return for" covers one price per line. The book allows
several commitments on each side of a reciprocity (two lines of goods for
one total to pay). That generalization, and parties who are neither
provider nor receiver (the book's flower order paid by a third person),
wait for a case.

A lot set aside for a customer is a commitment that names the lot itself
rather than its type. No separate reservation fact is needed for it.
