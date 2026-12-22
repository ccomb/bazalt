# Roadmap

Each step is usable on its own. Two invented cases set the order and test
each step ([ADR 0009](adr/0009-tests-from-invented-cases.md)): a fruit
importer first, a members' association second.

1. (Done.) A single definition of the ontology: Elm types generated from
   `message` ([ADR 0010](adr/0010-ontology-defined-once.md)).
2. (Done.) Services that announce what they handle, and refusals that
   reach the interfaces
   ([ADR 0001](adr/0001-ontology-and-capabilities.md)).
3. (Done.) The REA state on the Haskell side, as a pure library tested by
   journals ([ADR 0017](adr/0017-views-in-the-gateway.md)).
4. (Done.) The gateway: an HTTP API and an MCP server from one registry
   of operations ([ADR 0011](adr/0011-gateway-api-mcp-cli.md),
   [ADR 0019](adr/0019-one-operation-one-tool-one-route.md)), and the
   rules capability that checks each fact
   ([ADR 0018](adr/0018-rules-capability.md)).
5. (Done.) Contracts, commitments and their fulfilment: what is
   promised, called, delivered, left
   ([ADR 0022](adr/0022-clauses-and-fulfilment.md),
   [ADR 0026](adr/0026-commitment-within-a-commitment.md)).
6. (Done.) Rights and physical control: what an agent owns, and who
   holds each lot
   ([ADR 0021](adr/0021-rights-and-control.md)).
7. (Done.) Terms that create commitments, equivalences between resource
   types, and from them the schedule and the treasury per day and per
   currency
   ([ADR 0023](adr/0023-terms-create-commitments.md),
   [ADR 0008](adr/0008-currency-as-resource-type.md)).
8. (Done.) Deals as processes, shared costs and margin
   ([ADR 0025](adr/0025-deal-as-process-and-shared-costs.md)).
9. (Done.) Taxes, with each State as an agent
   ([ADR 0024](adr/0024-tax-law-as-contract-type.md)).
10. (Done.) What the association needs beyond the above: a scale that
    computes the fee, a fee paid in instalments, figures and group links
    that hold from a day
    ([ADR 0028](adr/0028-a-figure-holds-from-a-day.md),
    [ADR 0029](adr/0029-an-item-is-in-a-group-from-a-day.md)), and a fee
    rounded by its rule
    ([ADR 0031](adr/0031-a-computed-quantity-is-rounded-in-its-formula.md)).
11. (Done.) The command line of the gateway
    ([ADR 0019](adr/0019-one-operation-one-tool-one-route.md)).
12. (Done.) The
    ["requirements to configuration" skill](../skills/requirements-to-configuration/SKILL.md),
    applied to an invented requirements document. It relies on the
    [business to REA glossary](business-to-rea.md) and enriches it.

13. (Done.) Tables in the words of a client, read in a service beside the
    studio ([ADR 0034](adr/0034-a-table-is-configuration-over-a-view.md)).
    The table as a fact, over the schedule, the processes, the
    statement of an agent, what it owns and holds (its goods as its money),
    where it stands towards another agent month by month (its tax),
    what it received and handed over in the month or the year
    and the follow-up of commitments, which can be read for a contract
    given at reading, the service that lists the tables and shows one, and
    a row that opens the table that follows its contract, read as of the day
    its reader picks. What the tables still lack is listed in the ADR.

14. The status of an event, a commitment or a contract: proposed,
    validated, cancelled or auto
    ([ADR 0035](adr/0035-what-is-proposed-waits-for-a-yes.md)). Done: the
    fact, the views that read only what counts, the operations that say
    yes or no and list what waits, the table of follow-ups that shows what
    waits with its status, the page that lists for a person what an
    assistant entered. That page does not yet say yes or no.

Then, in no fixed order: rights of each
user ([ADR 0012](adr/0012-users-as-agents.md)), connectors to the outside
([ADR 0014](adr/0014-external-data-and-views.md)), facts entered from
documents, proposed and then validated, one service where a client reads its
tables, checks what an assistant entered and enters facts itself
([ADR 0039](adr/0039-one-service-to-read-check-and-enter.md)), questions
asked in a conversation, studio pages for the notions added since step 5.

Out of scope for now: scaling (several instances of the same service,
sharing the work between them).
