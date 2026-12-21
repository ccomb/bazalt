# 0037. The tax class of a sale is read from a table of groups when it is entered

Date: 2026-12-21. Status: accepted. Answers the question
[ADR 0024](0024-tax-law-as-contract-type.md) left open, without the scopes
it expected.

## Context

A fruit importer has purée kept by a warehouse company in France and by
another in Spain. Its workbook holds one small table: country of the
goods, country of the buyer, family of what is sold, rate.

| what is sold | kept in | to a buyer in | tax |
|---|---|---|---|
| 1,000 kg of purée | France | France | 5.5 % |
| 1,000 kg of purée | France | Spain | none, the buyer declares it |
| 1,000 kg of purée | Spain | France | none here, declared in Spain |

A tax law is a contract type whose terms fire on a type of event or of
commitment ([ADR 0024](0024-tax-law-as-contract-type.md)). So each row is
an event type of its own, "sold in France, 5.5 %", below "sale of goods".
Whoever entered a sale picked it, and the table was not in the journal.

An event type already says which agents may receive it and which resources
it may move, and `rules` refuses an event outside them
([ADR 0018](0018-rules-capability.md)). That checks a wrong buyer type or a
wrong family. It does not make the choice, and it knows nothing of where
the goods are.

## Decision

The table is groups, and the operation that records a sale reads it.

- A country is a group of agents, each from a day: one group for those who
  keep goods there, another for those who buy there. "Kept in France"
  holds the French warehouse company, "buyers in Spain" the Spanish maker.
- A row is a group of a group type, the table. It holds what it is for
  and the event type its sales are of: "kept in France", "buyers in
  Spain", the family "goods", and "sold from France to another country".
  A group holds items of any kind
  ([ADR 0036](0036-a-rule-a-business-gives-itself-is-a-group-a-view-reads.md)).
- `record_event` takes the table in `class_from`, and the event type above
  the classes as its type. It writes the event under the event type of the
  row that names, on the day, the lot, the receiver and each keeper of the
  lot. A keeper held some of the lot at the end of the day before without
  owning any of it, as a warehouse does, or is the seller itself when it
  keeps its own goods. A buyer that took delivery of a part owns it and is
  no keeper. Something names an agent or a lot when it is that item, a type
  above it or, for an agent, a group it is in.
- Of the rows that fit, those that name the lot most closely decide: the
  row of an article goes before the row of its family.
- Nothing is guessed. The sale is refused, with its reason, when what is
  sold is no lot, when no keeper held the lot the day before, when no row
  fits, or when two rows as close give two event types. The event type can
  always be given itself, without the table.

The reading is a pure function of the `rea` library
(`Rea.Balance.classOf`). No type of `message` changes: a command decides
from the state and writes facts, as the one that splits a cost does
([ADR 0025](0025-deal-as-process-and-shared-costs.md)).

## Consequences

- The journal holds the class that was found, not the reason. A table, a
  country or who kept a lot, corrected afterwards, does not move the sales
  already entered, where a workbook computes the rate again each time it
  is opened. No view lists the sales the table would now class otherwise.
- The keeper is read at the end of the day before. A lot that comes into
  a warehouse and is sold on the same day has no keeper to read: its class
  is given. So is the class of goods a buyer received before they were
  sold to it.
- An agent that bought a part of a lot and keeps the rest of it for the
  seller is not read as a keeper of that rest.
- A row does not say which of the things it holds is the keeper and which
  the buyer. Two groups per country keep the two apart. An agent that both
  keeps goods and buys them is in both: where two mirrored rows then fit a
  sale, it is refused, not guessed.
- Only a sale is classed: an event type that hands rights over. A return
  is the same exchange the other way round
  ([ADR 0027](0027-credit-note-as-return.md)), its receiver is the
  seller, and its type is given. So is the type of a service, which no one
  keeps.
- The country of the seller is not read. A business that sells from
  several countries of its own would need it.
- The studio does not read the table: who enters a sale there chooses its
  event type.

## What was not chosen

- **The entry keeps choosing**, with the table said in the instructions of
  whoever enters. Nothing catches a sale entered under the class of
  another warehouse.
- **A view lists the sales whose class disagrees with the table.** It
  finds the mistake after the fact, and the entry still has to know the
  table.
- **A term deduces.** A sale is entered under one event type and each tax
  holds only for the triggers whose parties, resource and place fit. It is
  the only way that follows a later correction. A term would need a
  condition on the buyer and the seller, a scope that holds the items in a
  group on a day, a condition on what is moved and one on who held it.
  The JSON of a term and of a scope would change, a journal written before
  would no longer be read, and `rules` would have to keep a commitment
  against a lot handed to another keeper or an agent moved to another
  country ([ADR 0023](0023-terms-create-commitments.md)).
