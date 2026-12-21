# Glossary

REA terms are those of Hruby's book (*Model-Driven Design Using Business
Patterns*) and of the code. Each term gives its definition, an invented
example, taken from a fruit importer or from a members' association, and
its state in the engine.

Page numbers refer to the printed book.

## Operational level: what happened

**Economic Resource**. A scarce, useful thing that the company wants to
plan, monitor and control. Importer: a lot of mango purée, euros, dollars.
Association: the money from membership fees. Page 19. State: partial.

**Economic Event**. An increase or decrease of a resource the company
controls. Importer: receiving a container, paying a supplier invoice.
Association: cashing a cheque. Page 23. State: partial.

**Economic Agent**. A person or organization that can control resources
and give up or receive control of them. Importer: an Indian producer, a
bottler customer. Association: a member. Page 33. State: done.

**Participation** (provide / receive). An event always has an agent that
provides and an agent that receives. State: done.

**Stockflow** (inflow / outflow). The link between an event and the
resource it increases (inflow) or decreases (outflow). Page 21. The
direction is not recorded: it is derived from the provider and the
receiver, for the agent who looks (ADR 0015). State: partial, only one
flow per event.

**Exchange**. A process where the company gives resources in return for
others. Importer: selling purée for dollars. Page 15. State: absent.

**Conversion**. A process that consumes or uses resources to produce
others. Importer: fresh fruit processed by a subcontractor. Page 41.
State: absent.

**Duality**. The link that balances what goes out and what comes in
within an exchange or a conversion. Without duality, no margin can be
computed. Pages 28 and 54. State: a commitment names the one it is given
in return for. The `rea` library values an event by what was promised in
return for the part it fulfils, and computes the margin of a process from
it. Conversions are absent.

**Value Chain**. The sequence of exchanges and conversions, linked by the
resources they pass on to each other. Page 65. State: absent.

## Commitment and policy level: what must or may happen

**Type**. The description of a homogeneous family of entities (resources,
events, agents…). Defined by configuration, never in the code. Importer:
"alphonso mango purée", "bottler customer". Page 88. State: done, with
hierarchy.

**Group**. A heterogeneous collection of entities, defined by a **Scope**
(a set algebra over types, groups and identifiers). Association: a local
section. Page 84. State: done. An item is in a group from a day, and a
quantity reads the groups of the day it was agreed on
([ADR 0029](adr/0029-an-item-is-in-a-group-from-a-day.md)).

**Commitment**. A promise of a future economic event. Importer: the volume
a customer announces for the next harvest. Page 93. State: a commitment
names its contract, what it is promised in return for and the larger
commitment it draws on. The `rea` library follows what is promised,
called and fulfilled.

**Fulfillment**. The link between a commitment and the event that
fulfils it, wholly or in part. State: recorded as a fact, with the
quantity fulfilled, and counted by the `rea` library in the follow-up of
a commitment, in what is settled of a due date and in the value of an
event. The rules capability refuses a fulfilment beyond what the
commitment promises, and one by an event that moves something else than
what it promises.

**Reservation**. A resource set aside for a commitment. Importer: the
stock reserved "on the boat" for a customer who has not confirmed. State:
absent.

**Contract**. A set of reciprocal commitments and of clauses that can
create other commitments (penalties). Importer: an annual contract with a
bottler, with an incoterm. Page 101. State: a contract type carries its
terms as data ([ADR 0023](adr/0023-terms-create-commitments.md)). The
`rea` library computes from them what is added to a price, when each part
falls due and the commitments they create.

**Schedule**. Future conversion commitments. Page 108. State: absent.

**Policy**. A business rule that forbids or flags an event. Importer: an
alert when a customer consumes more than its announced volume. Page 112.
State: the rules capability refuses what breaks the rules of the ontology
itself, the same for every client
([ADR 0018](adr/0018-rules-capability.md)). A rule a client configures
about who may provide what (a supplier approved for an article) is a
group that holds both, and the view `unlisted` lists what no such group
covers, without refusing it
([ADR 0036](adr/0036-a-rule-a-business-gives-itself-is-a-group-a-view-reads.md));
a configured rule that refuses is absent.

**Linkage**. The structure of resources, for example a bill of materials.
Page 119. State: absent.

**Responsibility**. A structure between agents. Association: a section
head. Page 122. State: absent.

**Control**. Having a resource physically, without owning it. Importer:
the carrier at sea, the warehouse keeper. Pages 56 to 58. State: an event
type says whether its events hand over rights, the thing itself, or the
rights back ([ADR 0021](adr/0021-rights-and-control.md),
[ADR 0027](adr/0027-credit-note-as-return.md)), and the `rea` library
computes what each agent holds apart from what it owns.

**Custody**. The responsibility of an agent of the company for specific
resources, which no event transfers. Importer: the person in charge of
the samples room. Page 125. State: absent.

## Behavioural patterns

**Identification**. The identity of the things represented, built from
fragments (free, fixed, sequence, date). Association: a member's number.
Page 159. State: done.

**Classification**. A hierarchy of categories. Page 166. State: covered
by Type and Group, to be confirmed.

**Location**. Where an event takes place. Importer: the port of departure
in Peru. Page 174. State: absent.

**Posting**. The history of interactions between agents. Page 180. State:
the journal provides it, with no dedicated view.

**Account**. A running balance computed from increases and decreases.
Importer: available stock, a dollar account. Page 186. State: the `rea`
library computes what each agent owns and holds of each resource and of
each resource type, today or at the end of a past day. An account is not
an item of its own.

**Materialized Claim**. The imbalance of an exchange made visible, like an
invoice. Association: the fee due. Page 194.
State: set aside. The balance due is computed, and an invoice is an
identified group of events and commitments
([ADR 0016](adr/0016-invoice-as-identified-group.md)). The statement of an
agent adds it up per partner: what is promised, settled and left, and what
was handed over beyond any promise.

**Reconciliation**. Matching events that balance each other. Page 201.
State: the word exists in the code to assign an event to a process; the
book's pattern is absent. A payment is matched to what it settles by a
Fulfillment, said when the payment is recorded or later.

**Due Date**. Due dates and their follow-up. Importer: the cash schedule.
Page 207. State: the `rea` library computes every due date with what
already settles it, and what falls due for one agent per day and per
resource type.

**Value**. Quantitative information computed by an **Expression** (a
formula). Association: fee = index × rate. Page 226. State:
done in the studio, in the `rea` library and in the gateway, without
units. A value holds from a day, and a quantity reads the values of the day
it was agreed on ([ADR 0028](adr/0028-a-figure-holds-from-a-day.md)); the
studio only knows the latest one. The gateway calls it a figure, since it
calls value what an event is worth.

**Equivalence**. A link between two resource types, which composes with
the others (a category). Three kinds: fixed and physical (1 tonne of
potato = 1000 kg of potato), dated and observed (today's euro/dollar
rate), agreed (catalogue price). The price actually agreed for a sale is
not an equivalence: it comes from the fulfilled commitment. Not to be
confused with Conversion, which is a process. See
[ADR 0008](adr/0008-currency-as-resource-type.md). State: recorded as a
dated fact between two resource types. The `rea` library converts at the
rate of a day, one way or the other, without composing equivalences yet.
An equivalence said of a type holds for the types below it that have none
of their own with the same other type
([ADR 0030](adr/0030-an-equivalence-holds-for-the-types-below.md)).
An equivalence names no agent, so the price list of one seller is not
said this way yet.

**Description**, **Note**. Free information attached to an entity. Pages
213 and 222. State: absent.

**Notification**. Telling users about a change. Page 217. State: absent.

## Terms specific to Bazalt

**Configuration**. The set of types, identifiers, values, groups and rules
that describe a client. All of the client's vocabulary lives there, never
in the code. See [ADR 0002](adr/0002-configuration-only.md).

**Table**. A view of the engine shown under the client's own words: the
rows it keeps, its columns under their headings, what the rows are
gathered by. It is a fact of configuration, read for an agent. It adds
up its columns and computes nothing else. See
[ADR 0034](adr/0034-a-table-is-configuration-over-a-view.md).

**Status**. Whether an event, a commitment or a contract counts: proposed
and cancelled do not, validated and auto do. It is said by a fact, so the
journal keeps who said yes or no and when. An item no fact gives a status
to counts. See
[ADR 0035](adr/0035-what-is-proposed-waits-for-a-yes.md).

**Business fact**. A journal entry validated by the ontology and the
capabilities: "commitment made", "event occurred", "reservation
released". See [ADR 0003](adr/0003-journal-of-business-facts.md).
