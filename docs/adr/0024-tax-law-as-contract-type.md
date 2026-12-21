# 0024. A tax law is a contract type whose terms apply to every exchange

Date: 2026-12-09. Status: accepted. Amends [ADR 0016](0016-invoice-as-identified-group.md). Amended by [ADR 0032](0032-a-created-commitment-binds-agents-among-a-scope.md): the tax also depends on who the buyer is. Amended by [ADR 0033](0033-a-correction-says-the-thing-again-in-its-place.md): the terms of a tax invoiced on a price are entered and corrected together.

## Context

An importer in France sells 10,350 € of purée at 5.5 %: the customer owes
him 10,919.25 €, and he owes 569.25 € to the State. He receives a storage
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

The price agreed between a seller and a buyer is the price before tax
([ADR 0022](0022-clauses-and-fulfilment.md)). For a taxed exchange, the
law has three terms:

- one **adds the tax to the price**: the buyer pays it to the seller with
  the rest, on the dates of the payment terms fired by what fires the
  tax, and otherwise on the date of the commitment;
- one creates a commitment from the seller to the State: the tax **due**;
- one creates a commitment from the State to the buyer: the tax
  **recoverable**.

For a purchase within the Union, the seller invoices no tax and owes
nothing. The law has two terms, and both concern the buyer: one creates a
commitment from the buyer to the State, the other from the State to the
buyer, for the same amount.

A commitment towards or from the State is in the currency of that State,
converted at the rate of the day of the exchange if the exchange is in
another currency.

The tax position of an agent towards a State over a period is a view: what
he owes the State minus what the State owes him.

## Consequences

Nothing in the engine knows what VAT is, nor any rate or country: a rate
is the share of a term, a country is a State agent and its contract type.

The same facts give the position of each participant
([ADR 0015](0015-flow-direction-depends-on-viewer.md)): the tax due of the
seller and the tax recoverable of the buyer come from one delivery.

ADR 0016 has an invoice set a payment commitment and a tax commitment.
Both still exist, and the invoice still brings them together, but nobody
enters them: the terms create them. Entering them by hand as well would
count the tax twice.

These commitments are the money side of the book's model. Its "government
services", which make each of them a balanced exchange, can be added by
configuration when a case needs them.

Choosing the regime from the countries of the goods and of the customer,
rather than by picking the type of the event, would need scopes that look
at the participants' groups. That was left for later:
[ADR 0037](0037-a-tax-that-follows-the-countries.md) has the operation
that records a sale read the type from a table of groups.
