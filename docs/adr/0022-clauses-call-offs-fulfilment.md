# 0022. Clauses of a contract, call-offs and fulfilment

Date: 2026-12-09. Status: proposed.

## Context

An importer signs with an ice-cream maker for 12,000 kg of mango purée
over the season, at 2.10 € per kg. The customer then calls 4,500 kg for
6 May, and later 2,700 kg for 20 May. Each call is delivered and invoiced.
The importer wants to know, at any time, what was promised, what was
called, what was delivered and what remains.

The ontology had commitments, but nothing tied a commitment to a contract,
to what is given in return for it, or to the event that fulfils it. The
contract was an empty shell.

The book gives the structure (p. 93 to 107). Commitments are the clauses
of a contract. Commitments given in return for each other are linked by
*reciprocity*. An event *fulfils* a commitment, wholly or in part, and one
event can fulfil several commitments. "The price calculation is not part
of REA" (p. 104): the price is what the reciprocal commitment promises.

The book is silent on one point: an order that draws on a volume already
committed. Its *Agreement* (p. 106) governs later orders but holds no
commitment at all.

## Decision

A commitment may say three things about its place in an agreement:

- the **contract** it is a clause of;
- the commitment it is given **in return for**. The two form a pair:
  18,000 kg of purée in return for 21,600 dollars. The agreed price of the
  goods is the ratio of the two quantities, here 1.20 dollar per kg, and it
  is stored nowhere else;
- the broader commitment it is made **within**: the call of 4,500 kg is
  made within the volume of 12,000 kg. It inherits its price.

A commitment also carries the date it was agreed on, besides the date it
is due. Payment terms such as "30 % on order" start from the first.

A new fact, **fulfilled**, links an event to a commitment for a quantity.
It is cancelled by the opposite fact, as a group link is.

From these the follow-up of a commitment is computed, never stored: what
is promised, what is called (the commitments made within it), what is
fulfilled (by events, on it or on what was called within it), what
remains, and the value of each event, which is the quantity fulfilled
times the agreed price.

The parties of a contract are not recorded: they are the providers and
receivers of its clauses.

## Consequences

An event that fulfils no commitment has no agreed value. A view says so;
it does not count it as zero.

The pair "in return for" covers one price per line. The book allows
several commitments on each side of a reciprocity (two lines of goods for
one total to pay). That generalization, and parties who are neither
provider nor receiver (the book's flower order paid by a third person),
wait for a case.

A lot set aside for a customer is a commitment that names the lot itself
rather than its type. No separate reservation fact is needed for it.
