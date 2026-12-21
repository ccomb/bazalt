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
| lot bought whole and sold unit by unit | Resource, named by the purchase and by each sale | the stock and the margin of its Process read it |
| money received in a month, money paid in a year | Events that hand rights over, added up between two days | the view `movements`; the stock keeps only the difference, and a return counts as one more movement, not as less sold. A table shows it since the start of the month or of the year it is read in |
| best-before day of a lot | a figure of the lot, "past its best-before day", worth 1 from the first day the lot is past it | `set_figure` with `since`; the view `figures` gives the day: the `since` of the first row of that name at 1. A day entered too late is corrected by 1 from the right day; one entered too early by 0 from it, then 1 from the right day. No table shows the day |
| supplier approved for an article, purchase from a supplier that is not | Group that holds the supplier and the article, each from a day; a view lists the Events no such Group covers | `add_group` without `holds`, `put_in_group`; the view `unlisted` ([ADR 0036](adr/0036-a-rule-a-business-gives-itself-is-a-group-a-view-reads.md)) |
| carriage of a lot | service Event received in the Process of the lot | it enters the cost per unit ([ADR 0025](adr/0025-deal-as-process-and-shared-costs.md)) |
| freight, storage, insurance shared by several lots | service Event split between their Processes, in proportion to the goods held | same ADR; the split is computed, never typed |
| stock of the week on the statement of a warehouse keeper | dated Value on each lot, which the split of the storage reads in place of the goods held | what the keeper counted is what it invoices on, and need not be what the Events say it holds |
| payment, collection | Economic Event | |
| invoice, credit note, pro forma | identified Group of events and commitments | [ADR 0016](adr/0016-invoice-as-identified-group.md) |
| document an assistant read (delivery note, supplier invoice), its lines to check, draft or final | Group of the events read from it, of a group type per kind of document; the lines wait as proposed; a group of groups says draft or final | [ADR 0035](adr/0035-what-is-proposed-waits-for-a-yes.md); `list_groups` counts the lines that count and those that wait |
| what a credit note takes off, goods sent back | Economic Event the other way round, of a type that hands rights back, with what is owed in return | [ADR 0027](adr/0027-credit-note-as-return.md) |
| buyer who cannot recover the VAT, private person | scope of the agents a created Commitment binds: the tax terms name the type of those who do not recover | [ADR 0032](adr/0032-a-created-commitment-binds-agents-among-a-scope.md) |
| fee due, VAT to pay over | payment Commitment | the balance due is computed |
| VAT to declare for a month, tax collected against tax deductible | the Commitments the tax terms created between the agent and the State, added up per month in which they arose | the view `position`, towards the State; a table shows it under the client's headings |
| VAT rate that depends on the country where the goods are kept and on the country of the buyer | table of Groups: a row holds the keepers, the buyers, the article or the family, and the Event Type its sales are of; the sale is written under the Event Type of the row that fits | `class_from` of `record_event`; the type found is kept as entered ([ADR 0037](adr/0037-a-tax-that-follows-the-countries.md)) |
| VAT charged and VAT recovered | Contract Type applied to every exchange: what it adds to a price, and two Commitments it creates, one from the seller to the State and one from the State to the buyer | the terms fire on an Event Type and on the types under it: what bears no tax is of a type that is not under it |
| matching of payments | Fulfilment: the payment Event is assigned to the Commitments it settles, when it is recorded or later | what settles nothing shows as paid in excess; the book's Reconciliation, which matches two events, is absent |
| cash schedule | view over Commitment and Due Date, per currency | computed by the gateway ([ADR 0017](adr/0017-views-in-the-gateway.md)) |
| cash in hand | what an agent owns of a currency: the money it received minus the money it paid | the view `stock`, kept to the currencies: the same view as for goods. It is below zero while the journal holds no money the agent had before |
| balance of a customer, of a supplier, what a member still owes | the same view added up per partner, with what was paid in excess | computed by the gateway |
| incoterm | the moments when rights and control pass | [ADR 0021](adr/0021-rights-and-control.md), to be confirmed |
| processing by a subcontractor | Conversion | |
| scale, index, rate | Value and Expression; the gateway calls a Value a figure, since it calls value what an event is worth | association |
| fee that is a share of the member's own income | Expression that reads a Value of the provider of the Commitment itself, not of a Group it is in | the income is a Value of the Agent, which holds from a day like any other |
| fees in whole euros from a given year on | Expression that rounds to a step read from a figure that holds from a day | `round_to_figure` of a commitment type ([ADR 0031](adr/0031-a-computed-quantity-is-rounded-in-its-formula.md)) |
| fee in whole euros, fee rounded up to the next euro, amount rounded to the cent | Expression that rounds its quantity to a step: to the nearest, up or down | the rounding belongs to the rule ([ADR 0031](adr/0031-a-computed-quantity-is-rounded-in-its-formula.md)) |
| price or rate voted for next year | Value that holds from a day | what was agreed before keeps its price ([ADR 0028](adr/0028-a-figure-holds-from-a-day.md)) |
| subscription whose price depends on a category | exchange whose return is a Commitment with no quantity typed: its type computes it from the figure of the member's Group | workshop |
| invoice number, member number | Identification | a numbering (`add_numbering`), then `number_item`: the number is assigned by `ident` |
| status, grade, step, category | Group, with Classification | association |
| member who changes category on a day | Group link that holds from that day | the fees agreed before keep their price ([ADR 0029](adr/0029-an-item-is-in-a-group-from-a-day.md)) |
| section head | Responsibility | association |
| report, dashboard, sheet of a workbook (what I have to pay, my deals and their margin) | Table over a view | the headings are the client's words; a figure no view gives is a view to add, not a formula ([ADR 0034](adr/0034-a-table-is-configuration-over-a-view.md)) |

## Words not yet mapped

| Business word | Lead |
|---|---|
| laboratory analysis of a lot | dated observation on the resource? |
| days left before the best-before day of a lot, lots with fewer than 30 days left | an expression that reads a day? Today the day is read from the view `figures` and the days are counted outside the engine |
| margin by type of customer and product | view over duality, per Group? |
| certificate a member must hold to use a machine | a Group that holds the member and the machine, as an approval does ([ADR 0036](adr/0036-a-rule-a-business-gives-itself-is-a-group-a-view-reads.md)), and a rule that refuses the Event? No configured rule refuses today |
| price list applied by itself (6 hours at 12 € make 72 €) | a Commitment quantity that reads the quantity of the Commitment it pays for and an Equivalence? Today the price of an exchange is the ratio of its two quantities, both typed |
| fee read from brackets of income (so much up to 1,500 €, so much above) | an Expression that compares a Value with thresholds? Today the member is put by hand in the Group of its bracket, which carries the amount |
| surcharge for joining late in the year | a Commitment quantity that reads the day it is agreed on? Today a second Commitment Type carries the surcharge, chosen by hand |
| free units beyond a volume in a period (the eleventh hour of a month) | a Commitment quantity that reads a running total of Events over a period? |
