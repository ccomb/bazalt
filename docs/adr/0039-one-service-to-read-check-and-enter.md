# 0039. A client reads, checks and enters in one service

Date: 2026-12-22. Status: accepted. Amends
[ADR 0001](0001-ontology-and-capabilities.md) and
[ADR 0034](0034-a-table-is-configuration-over-a-view.md). Applies
[ADR 0012](0012-users-as-agents.md) and
[ADR 0035](0035-what-is-proposed-waits-for-a-yes.md).

## Context

A fruit importer lets an assistant enter its documents, and what the
assistant enters counts at once. It reads the invoice of a carrier and
enters 2,000 € where the paper says 200. The accountant opens "À payer",
finds the amount too high, opens the contract of that line and wants to say
no, then to enter the right amount.

The workbook of the importer has three kinds of sheets. In some it says its
products, its price conditions and its taxes, once. In others it enters what
happens. The last ones compute what it reads. The studio does the first job,
and the reading service the last
([ADR 0034](0034-a-table-is-configuration-over-a-view.md)). For the second a
person has only the pages of the studio, made to configure, in the words of
the ontology and not in those of the importer. The operations of the gateway
do it for an assistant.

Two decisions stand in the way. The reading service writes no fact. And an
interface where facts are entered is built for its client and keeps its own
journal ([ADR 0001](0001-ontology-and-capabilities.md)), while only
configuration is to differ from one client to the next.

## Decision

**The reading service becomes the one where a client works.** It shows the
tables, lets a person say yes or no to what was entered, and enters facts. It
is the same program for every client. The studio stays the tool that
configures.

**A form is configuration over an operation**, as a table is over a view. It
says which operation of the gateway it calls, what it fixes, what it asks and
under which heading, in the words of the client. How it says so is decided
with the first form.

**What the service can write is a closed list**, as what it can read is. It
starts with the yes and the no of
[ADR 0035](0035-what-is-proposed-waits-for-a-yes.md). A browser names an
operation of the list, never any other of the gateway, and so does a form.

**It writes for a person it is told of, and for nobody else.** The proxy in
front of it says which agent makes each request, as it does in front of the
gateway, and the fact carries that author. A request that names no one can
only read. The status the proxy gives with that agent follows too: an
assistant named without it could say yes to its own entries, since nothing
else tells it from a person. The agent the tables are read for stays the one
the service was started for.

**What an assistant entered is listed for a person to check**, with who
entered it and when, whether it counts already or waits for a yes. A yes
carries what the item needs to count, but a no carries less: the engine
refuses a no to the contract of the carrier while the freight carried fulfils
it. The accountant says no to the amount owed alone, or to the freight and
then to its contract. The list says what an item is held by, so that a person
knows what to refuse first.

**It needs the engine to be within reach.** It keeps no journal: a fact that
cannot be sent is refused with its reason, and what was typed stays on the
page. A client that must enter facts without a connection still needs an
interface with its own journal.

## Why not a service of its own for entering

It would keep the reading service unable to write, whatever its faults, and
it could have its own journal and work offline. But who checks is who
corrects: the accountant above would change tool between the wrong amount and
its correction, and both tools would show the same tables. A service that
writes for no one it is not told of keeps most of the first advantage.

## Consequences

The program is the same for two clients, entry included: what differs is
their journal.

The proxy matters more than before: whoever reaches the service with the name
of a person writes as that person. The service must be reached through the
proxy only, and the proxy must replace that name when a browser sends one.

What each person may read, enter or approve is still to be decided
([ADR 0012](0012-users-as-agents.md)). Until then, everyone the proxy names
can do all that the service does.
