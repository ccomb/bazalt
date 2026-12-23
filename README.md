# Bazalt

Bazalt is an ERP engine based on the REA ontology (Resources, Events, Agents): it models any organization by configuration alone — no business-specific code, no database. Everything is event sourcing over append-only files, with state rebuilt in memory.

## Origin

Bazalt is the AI-assisted revival, as a single monorepo, of ideas first developed by hand in the [modelyz-* repositories](https://github.com/ccomb?tab=repositories&q=modelyz). The event flow of the original design solidified here — like lava into basalt.

## How a solution is built

A client's solution has three parts, and none of them is code inside Bazalt:

1. **A configuration**: the client's own notions (a member, a kilo of mango purée, a sales contract with its payment terms) expressed with the REA ontology, as messages in the journal. An AI agent can derive it from a requirements document, by following [`skills/requirements-to-configuration`](skills/requirements-to-configuration/SKILL.md); a person can enter it in `studio` or from the command line.
2. **The capabilities it needs**: optional services that each add one responsibility (identifiers, rules, connectors to external data), so the engine never grows bigger than the solution.
3. **Its interfaces**: tables in its own words over what the engine computes, which are configuration too ([ADR 0034](docs/adr/0034-a-table-is-configuration-over-a-view.md)), what an assistant entered, to which a person says yes or no in the same service, and, to come there, the forms where it enters facts ([ADR 0039](docs/adr/0039-one-service-to-read-check-and-enter.md)). A client that must enter facts offline needs an interface with its own event store, which resynchronizes on reconnect.

The ontology, in `message/`, guarantees that neither a user nor an AI agent can write something incoherent. Design decisions and their reasons live in [`docs/`](docs/).

## Architecture

- `message/` — shared Haskell library: the REA ontology (Resource, Event, Agent, Commitment, Contract, Process, Group, and their type hierarchies), its JSON codecs, and the message envelope.
- `rea/` — pure Haskell library: rebuilds the REA state from the journal and answers questions about it (who is in a scope, what a formula is worth, how an item is named), as the studio does in the browser. It also computes the views over exchanges, which the studio does not: what falls due, what each agent owns and holds, what a deal cost and earned.
- `store/` — central event store and orchestrator (WebSocket server on port 8081).
- `studio/` — the configuration tool, enough to try a solution: `back/` (Haskell, serves the SPA and relays browser ↔ store on port 8080) and `front/` (Elm SPA doing event sourcing in the browser via IndexedDB).
- `gateway/` — the API of the engine, for AI agents and programs: each operation is an MCP tool, an HTTP route (port 8082) and a subcommand of its command line.
- `tables/` — the service a client works in: it shows its tables, in its own words, and what an assistant entered, to which a person says yes or no, read for one agent (port 8083). It asks the gateway for all of it. The proxy in front of it names the agent that answers in the header `X-Bazalt-Agent`, as in front of the gateway: a request that names no one can only read.
- `ident/` — identifier capability (invoice, contract or quote numbers). `dumb/` — default capability, answering every fact that is not about identifiers.
- `rules/` — the capability that checks each fact against the journal and refuses it with a reason: a payment for a commitment that does not exist, a delivery of more than was called. It takes the place of `dumb`: a solution runs one or the other, never both.

Everything is JSON over WebSockets. Three levels of event sourcing: IndexedDB in the browser, one append-only JSON-lines file per service, and the store's file as the global source of truth.

## Build and run

Requires the versions of GHC, Elm and elm-format written in [`versions.env`](versions.env).

```bash
./build.sh              # build everything into build/
cabal test all          # run the tests
studio/rundev.sh        # build front + back, run the app on http://localhost:8080
store/rundev.sh         # run the central store on :8081
ident/rundev.sh         # run the identifier service
dumb/rundev.sh          # run the placeholder processor
rules/rundev.sh         # or, in its place, the processor that checks each fact
gateway/rundev.sh       # run the API and MCP server on :8082 (set BAZALT_GATEWAY_TOKEN first)
tables/rundev.sh --agent <identifier>   # show the tables of that agent on http://localhost:8083 (same token)
./build.docker.sh       # build the Docker image
./run.compose.sh        # run the full stack with docker compose
```

## Talk to the engine

Run the store, `dumb`, `ident` and the gateway, then point an MCP client at
the gateway, with its token and the identifier of the agent the client
speaks for:

```json
{
  "mcpServers": {
    "bazalt": {
      "type": "http",
      "url": "http://localhost:8082/mcp",
      "headers": {
        "Authorization": "Bearer <the token of BAZALT_GATEWAY_TOKEN>",
        "X-Bazalt-Agent": "<the identifier of an agent>"
      }
    }
  }
}
```

An empty journal has no agent yet: add the first agent type and the first
agent without the `X-Bazalt-Agent` header, then put the identifier of that
agent in it. From there the client can be told a business in plain words:
who the parties are, what is agreed, what happens, and what one wants to
know.

Add the header `"X-Bazalt-Status": "proposed"` and what the client enters
waits for a yes: the views do not count it until a person validates it
([ADR 0035](docs/adr/0035-what-is-proposed-waits-for-a-yes.md)).

Every tool is also an HTTP route: `POST /api/v1/<operation>` with the same
JSON input, and `GET /api/v1/openapi.json` describes them all. The tests of
the gateway enter the two invented cases of [`docs/cases/`](docs/cases/)
through these operations.

The same operations answer from a terminal, once the store and its
capabilities run:

```bash
cabal run -v0 gateway -- list
cabal run -v0 gateway -- describe add_type
cabal run -v0 gateway -- call add_type '{"kind": "agent_type", "name": "Company"}'
```

A call prints the JSON the route would answer, and exits with 0 when it is
done, 1 when it is not, 2 when no answer came in time. `--as` names the agent
who asks, and `-` in place of the input reads it from the standard input.
The command line needs no token: it speaks to the store itself, so it runs
where the store can be reached. Run the calls that write one after the
other: two at the same moment can each replace what the other wrote.

## License

Apache-2.0.
