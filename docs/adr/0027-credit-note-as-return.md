# 0027. A credit note is an exchange the other way round

Date: 2026-12-09. Status: proposed. Amends one sentence of
[ADR 0016](0016-invoice-as-identified-group.md), and gives a third value to
what an event type hands over ([ADR 0021](0021-rights-and-control.md)).

## Context

A warehouse keeper invoices a month of storage, then takes 36.00 € off it:
a credit note. A supplier takes back 200 kg of a lot that arrived damaged.
Real invoices carry such lines with a negative amount, and the cost of the
lot they concern must drop by that much.

A negative quantity would say it in one line, but it contradicts what an
event is: who provides and who receives say the direction
([ADR 0015](0015-flow-direction-depends-on-viewer.md)), and a quantity of
minus one would say the opposite of its own provider and receiver.

Lowering the price of the invoice line that was entered would rewrite a
fact that was true when written. The tax of the first invoice was due for
its month, and the credit belongs to a later one.

The book has the answer for goods: the *Product Return* (p. 265) is an
event of the same exchange, in the opposite direction, and the money that
comes back is another. It adds that what is returned may be worth less
than what was sold. ADR 0016 only said that a credit note "reduces a
payment commitment".

Nothing in the flows tells a return from a trade. Goods handed back to a
supplier look like a sale to it. Goods a customer hands back look like a
purchase from it. An importer does sell part of a lot back to the grower it
came from, and a customer who once returned goods buys again. A credit
note also comes for a line invoiced before the journal started, which the
journal never held. So the return has to be said.

## Decision

A credit note, like goods sent back, is an exchange the other way round.
The buyer hands back what the credit names and the seller owes the amount
of the credit in return. For the storage above: Soleil Import hands one
storage back to Entrepôts du Quai, which owes it 36.00 €.

The type of the event says it hands rights back. An event type hands over
the rights on a resource, the resource itself, or **the rights back** to
who had handed them over. For what an agent owns, rights handed back are
rights like any others, and they count in the same balance.

A type that hands rights back is placed under the type it undoes: "service
credited in France" under "service in France". The terms that fire on the
parent fire on it too, so the same taxes apply with no change to the law:

- with a tax of 20 %, the keeper owes 43.20 €, Soleil Import owes the State
  the 7.20 € it had recovered, and both belong to the month of the credit;
- the schedule shows 43.20 € to receive beside the invoice to pay. Paying
  the difference is two payments, or one each way.

In the summary of a deal
([ADR 0025](0025-deal-as-process-and-shared-costs.md)), such an event is
neither a purchase nor a sale. What the agent hands back lowers the cost of
the deal by what is promised in return for it, and what it kept by the
quantity handed back. What is handed back to the agent lowers its revenue
and what it sold the same way. The deal that cost 21,528.00 € for 18,000 kg
costs 21,492.00 € after the credit, 1.194 € per kg. Had Givre et Fils
returned 100 kg worth 230.00 €, the deal would have sold 7,100 kg for
16,330.00 €. A thing handed back whole, or for more than came in, is no
longer a thing of the deal.

A credit that takes nothing back and only lowers a price names a resource
type, for a quantity of 1, and never a lot: a lot named would be counted as
partly gone back. The storage above is such a credit. A grower that takes
540.00 € off the lot A-01 is another: the lot stays 18,000 kg, and its
cost drops to 20,988.00 €. On goods, the credit names a resource type made
for it, one "price reduction", and not the goods: naming "one alphonso
purée" gives the same cost, but shows Soleil Import one kilo short in its
stock, and the credit moved no purée. On a service, which no stock counts,
the credit names the service, as the storage above.

## Consequences

No negative quantity anywhere, and no operation of its own: a credit note
is entered with the two gestures of any exchange, under an event type that
says what it is.

A credit can name something the deal never received, such as a line
invoiced before the journal started: the cost drops all the same. Nothing
checks that what is handed back had been handed over, nor that it is worth
no more: the book notes that a return may be worth less than the sale.

A price lowered with nothing handed back has no notion of its own. Said as
one unit of a type handed back, it leaves what the buyer owns of that type
short by one. This is of no consequence for a service, and is why a
reduction on goods names a type made for it and not the goods.

One more event type per kind of return, each under the type it undoes.

A credit on a cost that was shared between several deals is split like
that cost was, by the same key.

The credit note as a numbered document is a group, as ADR 0016 says of
every document.
