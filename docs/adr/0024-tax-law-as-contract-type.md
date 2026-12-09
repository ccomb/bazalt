# 0024. A tax law is a contract type whose terms apply to every exchange

Date: 2026-12-09. Status: accepted.

## Context

An importer in France sells 9,450 € of purée at 5.5 %: the customer owes
him 9,969.75 €, and he owes 519.75 € to the State. He receives a storage
invoice of 342 € at 20 %: he owes 410.40 € to the warehouse keeper, and
the State owes him 68.40 €. He buys 3,300 € of purée in Italy: no tax on
the invoice, but he owes 181.50 € to the State and the State owes him the
same amount. With a warehouse abroad, a second State comes in, with other
rates.

The book treats tax as a purchase from a vendor like any other, the
government (p. 303): the company resells "government services" to its
customers, buys some with each purchase, and settles the difference each
period. The owed tax is an account.

## Decision

Each State is an agent. A tax law is a contract type, and its terms
([ADR 0023](0023-terms-create-commitments.md)) apply to every exchange in
their scope, not only to the clauses of one contract. The tax regime of an
exchange is given by the type of its event or of its commitment (domestic
sale at the reduced rate, service at the standard rate, purchase within
the Union), which the scope of each term selects.

For an exchange between a seller and a buyer, the terms of a law create up
to three commitments, in the currency of the State, converted at the rate
of the day if the exchange is in another currency:

- from the buyer to the seller: the tax added to the price;
- from the seller to the State: the tax due;
- from the State to the buyer: the tax recoverable.

For a purchase within the Union, only the last two exist, and both concern
the buyer: a debt and a claim of the same amount.

The tax position of an agent towards a State over a period is a view: what
he owes the State minus what the State owes him.

## Consequences

Nothing in the engine knows what VAT is, nor any rate or country: a rate
is the share of a term, a country is a State agent and its contract type.

The same facts give the position of each participant
([ADR 0015](0015-flow-direction-depends-on-viewer.md)): the tax due of the
seller and the tax recoverable of the buyer come from one delivery.

These three commitments are the money side of the book's model. Its
"government services", which make each of them a balanced exchange, can be
added by configuration when a case needs them.

Choosing the regime from the countries of the goods and of the customer,
rather than by picking the type of the event, would need scopes that look
at the participants' groups. That is left for later.
