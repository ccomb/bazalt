# 0034. A table shown to a client is configuration over a view

Date: 2026-12-11. Status: proposed. Amends [ADR 0001](0001-ontology-and-capabilities.md). Applies [ADR 0017](0017-views-in-the-gateway.md) and [ADR 0015](0015-flow-direction-depends-on-viewer.md). Amended by [ADR 0039](0039-one-service-to-read-check-and-enter.md): the reading service is also to write what a person approves or enters.

## Context

A fruit importer follows its business in a workbook. One sheet lists what
it has to pay, supplier by supplier, with a total per currency. Another
gives the stock of each lot in each warehouse. A third gives what each
deal cost and earned. The sheets are filled by hand from the same
purchases, the same deliveries and the same payments, and they drift
apart.

The engine already answers such questions: the views give the schedule,
the stock, the statement of an agent, the summary of a process
([ADR 0017](0017-views-in-the-gateway.md)). They answer in the words of
the ontology (provider, receiver, resource type), to a program that knows
which view to call and with what.

The studio is the configuration tool. It shows and edits types, agents and
events; it shows no view, and it is not what a client works with every
day. Until now the vision gave each client an interface built for it.

Each sheet of the workbook comes down to five choices: which view, asked
with what, which of its rows are kept, which of its columns under which
heading, and what the rows are gathered by. "What I have to pay" is the
schedule, asked for the importer; the rows kept are those where it
provides a currency; the columns are the due date, the receiver and what
is left, headed "Échéance", "Fournisseur" and "Reste dû"; the rows are
gathered by receiver.

## Decision

**A table is a fact of configuration.** It has an identifier and a name,
and it says the five choices above. It is written in the journal like any
other fact: dated, attributed, reversible, and within reach of the AI
agent that builds a solution. The words of the client (the name of the
table, the heading of each column) are in it, and nowhere in the code.

**A table names its view and its columns from closed types.** The views a
table can be made from, and the columns each has, are closed types of
`message`: a table with a column its view does not have cannot be built.
What computes a table is written against those types, so a view they name
and nothing computes does not compile.

**What a view is asked with has a stated origin.** Each parameter is
either the agent the table is read for, or a value fixed in the table (a
group, a contract), or a value chosen when the table is read (a day, a
period).

**A table is read for an agent, which is not the one who reads it.** The
direction of every flow depends on the agent one looks from
([ADR 0015](0015-flow-direction-depends-on-viewer.md)): a table says "the
agent it is read for", never one agent. A user is an agent of its own
([ADR 0012](0012-users-as-agents.md)), and it reads the tables of the
company it works for: the agent a table is read for is given with each
reading, apart from the author of a request. The reading service is
started for one agent and reads every table for it.

**Rows are kept by their direction and by what they name.** A table keeps
the rows where the agent it is read for provides, or receives, or both. It
keeps the rows that name an item of a given type or of a given group: the
resource types that are currencies, the agents that are suppliers. Rows
are gathered the same way: by a column, or by the type or the group of
what a column names, as in a margin per family of products.

**`rea` computes the table, the gateway serves it.** One operation takes a
table and the agent it is read for, and gives the finished rows, groups
and totals under the headings of the client. Keeping, gathering and
totalling are computation, and an interface redoes none
([ADR 0017](0017-views-in-the-gateway.md)). A total never adds two
resource types, nor what an agent provides with what it receives: the
totals of a view stay those the view computes. The problems the view
reports come with the table and are shown.

**A row opens another table.** A table says which table its rows open,
and the row gives what that table is read with. A contract is the only
value a table takes from its reader so far, so a row gives its contract: a
line of the schedule opens where its contract stands, and a row in no
contract opens nothing. Nor does a row whose contract waits for a yes
([ADR 0035](0035-what-is-proposed-waits-for-a-yes.md)), unless the table to
open shows what waits. What opens is a table like
any other, with its own headings in the words of the client. A view that
gives one record is a table of one row.

**A table computes nothing of the business.** A figure that no view gives
is a view missing in `rea`, added there as a general notion and tested by
an invented journal. It is never a formula in a table.

**A reading service shows the tables.** It is a service of its own, beside
the studio, the same for every client. It lists the tables of the journal
and shows one. It is a client of the gateway: it keeps no journal and
writes no fact. This amends [ADR 0001](0001-ontology-and-capabilities.md),
where every client interface is built for its client and keeps its own
journal: that still holds for an interface where facts are entered.

## Consequences

A client that only reads costs its tables, not a program. A screen that is
truly apart (a drawing, a map) can still be built for one client, against
the gateway, in that client's own repository.

The same tables reach an AI agent through the gateway: asked what the
importer has to pay, it reads the client's table for the importer and
answers in the client's words.

The reading service does not work offline. It enters nothing, so nothing
is lost.

The reading service holds the token of the gateway, with which anyone can
write as any agent. It must reach the gateway on the same machine.

Nothing says yet which agents a user may read a table for: whoever reaches
a reading service reads every table for the agent it was started for. The rights of each
user ([ADR 0012](0012-users-as-agents.md)) and what a partner may see
([ADR 0015](0015-flow-direction-depends-on-viewer.md)) are still to be
decided, and a reading service must not be opened to a partner before.

A table can fix a group or a contract that is removed afterwards: the
rules check no configuration, and the table then reports that it finds
nothing.

A view added to the gateway without being named in the closed type is out
of reach of the tables: nothing refuses it.

A period is said from the day a table is read. A table of what an agent
received and handed over counts since the start of the month or of the year
of that day: a first day written in the table would be out of date the
month after. A past month is read as of its last day. A year that does not
start in January, a week or a quarter are not said yet.

A table is read for an agent, and with a contract when it follows one: a
contract is the only value a row gives to open a table with. The views
that take something else have no table yet: how much of an event answers
promises, the parts of events a process is made of (a row names its
process, and no table is read with one), the share of one commitment that
was called, the lines of an invoice with their net total (the schedule
of a group of commitments), the figures of an item, and what an agent
received that no group lists.

A table of the schedule lists what an agent provides and what it receives,
and totals one way at a time: none adds up both ways day by day, as the
schedule of an agent does.

Work this decision asks for, beyond the table itself:

- no view gives the type or the group of what a row names;
- the follow-up refuses a commitment a term created: a tax line of the
  schedule opens the table of the contract of the sale it is owed on,
  where the tax itself has no row;
- no table gives the movements of one lot, and no view its changes of
  keeper: `movements` gives what came in and went out of each lot;
- a line of a statement gathers several commitments and names none;
- a line of what an agent owns and holds does not say who holds what it
  owns.

Charts are left out until a table calls for one.
