# 0021. An event type transfers rights, or physical control

Date: 2026-12-09. Status: accepted, amended by
[ADR 0027](0027-credit-note-as-return.md): an event type can also hand
the rights back.

## Context

A fruit importer buys 18,000 kg of mango purée in India. From the day the
container is loaded, the purée is his, but he does not have it: a carrier
has it at sea, then a warehouse keeper holds it for him, and a customer
finally takes it. "What do I own?" and "where is lot 42?" are two
different questions, with two different answers.

The book says the same: "The economic agent that holds the rights can be
different from the economic agent that physically has the economic
resource under its control" (p. 56). Exchange events move rights;
conversion events such as transport or storage move only physical control
(p. 49 and 57). What the book calls *Custody* (p. 125) is something else:
a responsibility inside the company, which no event transfers.

Until now an event only said who provides and who receives. Nothing said
what passes from one to the other.

## Decision

Each event type says what its events transfer: the **rights** to the
resource, or its **physical control**. One event transfers one of the two.
A delivery that hands over both the goods and their ownership is two
facts, and often not between the same agents: the warehouse keeper gives
up control, the importer gives up the rights.

Two balances follow, each computed for an agent, a resource or a resource
type, and a date ([ADR 0017](0017-views-in-the-gateway.md)):

- what the agent has rights to: received minus provided, over the events
  that transfer rights. This is "my stock", whoever holds it;
- what the agent has under control: the same over the events that transfer
  control. This is "where the lot is".

A place is, for now, the agent that has control: the carrier, the
warehouse keeper, the customer.

## Consequences

Neither balance assumes a company at the centre
([ADR 0015](0015-flow-direction-depends-on-viewer.md)): the warehouse
keeper sees what he holds for others with the same facts.

Geography (the port of departure, the route) is not modelled. The
*Location* pattern of the book (p. 174) will come with a case that needs
it. So will *Custody* in the sense of the book. An incoterm says when
rights and control pass: it is read from the two kinds of events, with no
notion of its own.
