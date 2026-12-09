# What the skill reported on the shared woodworking workshop

*The report a language model wrote after following the skill on
[the requirements beside it](requirements.md), through the MCP tools of the
gateway, from an empty journal checked by the `rules` capability. It is
kept as it came, as the example of what the skill produces. Every figure
of its second table was read in a view of the engine.*

I've entered the whole document into the engine and checked every example figure against the engine's views: all of them match. Three rules from the document could not be set up, and the authors need to answer a few questions (below).

## 1. Words, notions and operations

| Word in the document | Notion | Operation |
|---|---|---|
| the cooperative (The Shared Bench) | Economic Agent | already there |
| member (Ines, Marius) | Agent of type Person, in a category Group | `add_type`, `add_item`, `put_in_group` |
| sawmill, carrier | Agent of type Company | `add_item` |
| French State (collects VAT) | Agent of type State | `add_item` |
| euro | Resource Type | `add_type` |
| oak board | Resource Type | `add_type` |
| lot of 40 oak boards | Resource of 40 boards, followed on its own | `add_resource` |
| yearly subscription, machine hour, carriage | Resource Types (services) | `add_type` |
| 12 € an hour | Equivalence 1 machine hour = 12 €, from 1 Jan 2026 (the start date is my assumption) | `define_equivalence` |
| member category (Hobbyist, Professional) | Group type with one category per member, and its Groups | `add_group_type`, `add_group` |
| subscription price per category (120 / 300, then 132 from 1 Jan 2027) | Figure "Subscription" carried by each category Group, with a start date | `set_figure` |
| Ines becomes a professional on 1 July 2027 | moved into the Professional group from that day | `put_in_group` with a start date |
| taking a subscription | an exchange in a Membership contract; the fee amount is computed from the category figure | `add_commitment_type` with quantity, `agree_exchange` |
| "due 30 days after taking it" | payment term on the subscription when agreed, plus 30 days | `add_payment_term` |
| booking a machine | an exchange in a Machine time contract | `agree_exchange` |
| "due at the end of the month" | payment term when the hours are used, to the end of the month | `add_payment_term` |
| purchase from the sawmill | Contract and Commitment naming the lot | `agree_exchange` |
| "pay 30 days after delivery" | payment term on the delivery, VAT included | `add_payment_term` |
| sale of boards to a member | Contract and Commitment naming the lot | `agree_exchange` |
| delivery, carriage, machine use, subscription granted | Economic Events that hand over rights | `add_event_type`, `record_event` |
| payment | Economic Event (euro) fulfilling what is owed | `record_event` |
| French VAT 20 % | contract type applied to every exchange, triggered by a timber delivery: VAT added to the price, plus two created commitments (seller owes the State, State owes the buyer) | `add_contract_type`, `add_price_addition`, `add_created_commitment` ×2 |
| "no VAT" (subscription, machine time, carrier) | no tax term on those event types | — |
| the lot followed as a deal | Process "Oak lot of 2 March 2026", which holds the purchase, the carriage and the sale | `add_item` process, `record_event` process |

## 2. The examples: document figure vs engine figure

| Question | Document | Engine | View used |
|---|---|---|---|
| Ines, 2026 subscription | 120, paid 15 Jan | 120, settled 120, due 9 Feb | schedule |
| Marius, 2026 subscription | 300, paid 150 | 300, settled 150, left 150 (overdue since 9 Feb) | schedule |
| Marius, machine time | 72, unpaid, due end of month | 72, left 72, due 31 Mar | schedule |
| **Q1** Marius on 31 Mar 2026 | (not totalled) | promised 372, settled 150, left 222 | statement |
| **Q1** Ines on 31 Mar 2026 | 120 + 324 paid | promised 444, settled 444, left 0 | statement |
| **Q2** sawmill | 720 + 144, 30 days after 2 Mar | 864 due 1 Apr 2026 | schedule |
| **Q2** carrier | 60, paid that day | 60, settled | schedule |
| **Q2** State (VAT on the sale) | 54 | 54 due 31 Mar | schedule |
| **Q3** lot cost in all | (not stated) 720 + 60 | 780 | process_summary |
| **Q3** cost per board | (not stated) | 19.5 | process_summary |
| **Q3** sold / its cost / revenue / margin | 10 boards, revenue 270 | 10 / 195 / 270 / 75 | process_summary |
| **Q3** boards left | (not stated) | 30 | stock |
| **Q4** VAT March 2026 | we owe 54, State owes us 144 | owes 54, owed 144, balance +90 | position |
| **Q5** Ines subscription 2026 / 2027 / 2028 | 120 / 132 / 300 | 120 / 132 / 300 | schedule |

The engine computed every figure in this table, and none was typed in by hand to make a match.

## 3. Words not mapped

| Word | What would be needed |
|---|---|
| safety certificate less than two years old; refuse the panel-saw booking otherwise | A dated observation on the member (certificate date), plus a Policy that refuses an event of a given type on a given resource (the panel saw) when it is missing or older than 2 years. The engine has no refusal rule I can configure. Same gap as "supplier certification". |
| the eleventh hour in a month and after are free | A volume scale on a commitment quantity, counting the member's hours over the calendar month. The commitment quantity formula only reads numbers and group figures, not a running monthly total. |
| price = hours × 12 € | I recorded the 12 € rate as an equivalence, but typed the 72 € on the commitment by hand, because a commitment quantity cannot read the quantity of the commitment it pays for. It should be "written once, on the type". |
| panel saw (a machine told apart from the others) | Only needed for the safety-certificate rule. It would be a Resource, but booking per machine is not configured. |

## 4. Questions for the authors

1. **VAT payment date:** when is the VAT paid to, or recovered from, the State? I assumed the end of the month in which it arises.
2. **Ines's VAT:** Ines is a hobbyist and cannot recover VAT. The VAT rule still creates "State owes Ines 54 €" in her own view. The cooperative's figures are unaffected. Should recovery be limited to buyers who are registered for VAT?
3. **When a timber sale is due:** nothing says when a member must pay for boards. I set the sale date (14 March); she paid on 20 March.
4. **Order dates:** when was the order to the sawmill placed? I took 2 March, the delivery day. Was Marius's machine booked on 12 March or earlier?
5. **Start date of the 12 €/hour rate:** I took 1 Jan 2026. Also, are machine hours counted per started hour, or rounded some other way?
6. **2027 and 2028 subscriptions unpaid:** they stand at 132 and 300, both unpaid. Is that right, or were they paid?
7. **Category before 2026:** since when has each member been in their category? I took "from the beginning".
8. **What the document means by "per board":** cost per board is 19.5 € with the carriage spread over all 40 boards, including the 30 unsold. Is that what you mean?
9. **Free hours:** is the eleventh hour free counted per member per calendar month, across all machines?

## 5. Rows to add to the glossary

I can't edit files, so these are the rows I would add to `docs/business-to-rea.md`.

**Mappings:**

| Business word | REA notion | Remark |
|---|---|---|
| member category (hobbyist, professional) | Group with a figure, one per item | the fee type reads the figure of the member's group; a change of category is `put_in_group` with a start date |
| price voted for next year | Figure set with a start date | earlier subscriptions keep their price |
| subscription | an exchange: a service in return for a fee whose quantity is computed | tested on this case |
| hourly rate of a service | Equivalence service unit → currency | the quantity on each commitment is still typed (see gap) |
| lot bought and sold unit by unit | Resource of n units, named by the purchase and by each sale | stock and the process margin read it |
| carriage of a lot | service event in the lot's process | it enters the cost per unit |
| VAT collected and recovered | contract type applied to every exchange: a price addition and two created commitments | confirmed by this case |
| "too small to charge VAT", "no VAT on X" | no tax term on that event type | |

**Words not yet mapped:**

| Business word | Lead |
|---|---|
| safety certificate required before using a machine | dated observation on the agent, checked by a Policy that refuses an event? (same as supplier certification) |
| volume scale (11th hour free in a month) | commitment quantity that reads a running total per period? |
| price = quantity × rate, written once on the type | commitment quantity that can read the quantity of the commitment it pays for? |
| buyer who cannot recover VAT | condition on the created commitment depending on the type or group of the receiver? |
