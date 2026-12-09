# From business vocabulary to REA notions

This glossary is reusable from one client to the next. It maps a business
word to an REA notion (see the [REA glossary](glossary.md)). The skill that
turns a requirements document into configuration consults it, and enriches
it with each client. A word it cannot map signals a possible gap in the
ontology: it is noted in the last section, and never worked around with a
special case.

Mappings marked "to be confirmed" have not yet been tested by a case.

## Mappings

| Business word | REA notion | Remark |
|---|---|---|
| customer, supplier, producer, forwarder | Economic Agent | the role is a Type or a Group of agents |
| member | Economic Agent in a Group | association |
| prospect, lead | Economic Agent in a "prospect" Group | to be confirmed |
| sales opportunity | Contract in draft state | to be confirmed |
| currency (euro, dollar) | Resource Type | never a unit ([ADR 0008](adr/0008-currency-as-resource-type.md)) |
| kg of mango purée | Resource Type | "1 kg of potato" = 1 × type "kg of potato" |
| exchange rate, catalogue price | Equivalence | dated and observed for exchange rates, agreed for the catalogue |
| agreed price of a sale | quantity of a Commitment of the Contract | never stored in the event |
| purchase order, annual contract | Contract | |
| volume announced by a customer | Commitment | |
| reserved stock | Commitment that names the lot | [ADR 0022](adr/0022-clauses-and-fulfilment.md) |
| delivery, receipt | Economic Event (outflow, inflow) | |
| payment, collection | Economic Event | |
| invoice, credit note, pro forma | identified Group of events and commitments | [ADR 0016](adr/0016-invoice-as-identified-group.md) |
| what a credit note takes off, goods sent back | Economic Event the other way round, of a type that hands rights back, with what is owed in return | [ADR 0027](adr/0027-credit-note-as-return.md) |
| fee due, VAT to pay over | payment Commitment | the balance due is computed |
| matching of payments | Reconciliation | |
| cash schedule | view over Commitment and Due Date, per currency | computed by the gateway ([ADR 0017](adr/0017-views-in-the-gateway.md)) |
| balance of a customer, of a supplier, what a member still owes | the same view added up per partner, with what was paid in excess | computed by the gateway |
| incoterm | the moments when rights and control pass | [ADR 0021](adr/0021-rights-and-control.md), to be confirmed |
| processing by a subcontractor | Conversion | |
| scale, index, rate | Value and Expression; the gateway calls a Value a figure, since it calls value what an event is worth | association |
| invoice number, member number | Identification | assigned by `ident` |
| status, grade, step | Group, with Classification | association |
| section head | Responsibility | association |

## Words not yet mapped

| Business word | Lead |
|---|---|
| supplier certification | dated observation on the agent, checked by a Policy? |
| laboratory analysis of a lot | dated observation on the resource? |
| margin by type of customer and product | view over duality, per Group? |
