# Roadmap

Each step is usable on its own.

1. (Done.) A single definition of the ontology: Elm types generated from `message`
   ([ADR 0010](adr/0010-ontology-defined-once.md)), and a fix for the wrong
   JSON key of `Scope` (`"scpe1"` written instead of `"scope2"`).
2. The gateway service, with MCP and a command line
   ([ADR 0011](adr/0011-gateway-api-mcp-cli.md)).
3. The REA notions missing from `message`: duality, fulfilment,
   reservation, claim, equivalence, contract. Each comes with a real or
   imagined use case ([ADR 0006](adr/0006-rea-coverage-through-cases.md))
   and a test ([ADR 0009](adr/0009-tests-from-invented-cases.md)).
4. The balance capability
   ([ADR 0014](adr/0014-external-data-and-views.md)).
5. The "requirements to configuration" skill, applied to an invented
   requirements document from a fruit importer. It relies on the
   [business to REA glossary](business-to-rea.md) and enriches it.

Out of scope for now: scaling (several instances of the same service,
sharing the work between them).
