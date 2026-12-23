# The services: what each one does, and how each keeps its data

Bazalt has no database. A service keeps the messages it has seen in an
append-only journal of its own, and rebuilds what it needs in memory by
reading it when it starts: a file with one JSON message per line, IndexedDB
for the browser. The gateway keeps none and asks the store for
everything when it starts; the service of the tables keeps none either, and
asks the gateway each time. The file of the store is the source of truth: a
service asks it for what it lacks.

```mermaid
flowchart LR
    subgraph interfaces["Interfaces: where facts are entered and shown"]
        browser["<b>Browser</b> (Elm studio)<br/>journal: IndexedDB<br/>memory: the REA state"]
        studio["<b>studio/back</b> :8080<br/>serves the page, relays<br/>journal: its file"]
        gateway["<b>gateway</b> :8082<br/>MCP tools, HTTP routes, command line<br/>no journal<br/>memory: the REA state"]
        client["MCP client, HTTP client,<br/>a client's own interface"]
        tables["<b>tables/back</b> :8083<br/>serves the page of the tables<br/>no journal, no memory"]
        reader["<b>Browser</b> (page of the tables)<br/>reads, says yes or no"]
    end

    store["<b>store</b> :8081<br/>keeps every message, routes by role<br/>journal: the source of truth"]

    subgraph processors["Processors: they answer each request"]
        ident["<b>ident</b><br/>gives identifiers their next number<br/>journal: its file<br/>memory: the last number of each sequence"]
        rules["<b>rules</b><br/>checks each fact against the journal<br/>journal: its file<br/>memory: the REA state"]
        dumb["<b>dumb</b><br/>accepts every fact<br/>journal: its file"]
    end

    browser <-->|WebSocket| studio
    client -->|"HTTP, with the token"| gateway
    reader -->|HTTP| tables
    tables -->|"HTTP, with the token"| gateway
    studio <-->|WebSocket| store
    gateway <-->|WebSocket| store
    store <-->|"requests about identifiers"| ident
    store <-->|"every other request"| rules
    store <-.->|"in place of rules"| dumb
```

A solution runs `rules` or `dumb`, never both.

## What each service is in charge of

| Service | In charge of | Role it announces to the store | Its journal | What it holds in memory |
|---|---|---|---|---|
| `store` | Keeping every message in the order it arrived, and passing each one on: to every interface, and to the processors that handle its kind | (it is the server) | `data/messagestore.txt`, the source of truth | The whole journal, to give each service that connects what it lacks without reading the file again, the requests not answered yet, and who is connected with which role |
| `ident` | Numbering: it completes an identifier that asks for the next number of a sequence | Processor of the kinds about identifiers | Its own file | The last number given in each sequence, and the requests not answered yet |
| `rules` | Saying whether a fact may enter the journal: `Processed`, or `Error` with the sentence that says what to correct | Processor of every other kind of fact | Its own file | The REA state of the facts accepted so far, and the requests not answered yet, in the order the store sent them |
| `dumb` | The default processor: it accepts every fact, so that each request gets its answer | Processor of every other kind of fact | Its own file | The requests not answered yet |
| `studio/back` | Serving the studio's page, and relaying between the browsers and the store | Interface | Its own file | Every message of its file, to give a browser what it lacks |
| browser (the Elm studio) | The configuration tool: entering and showing facts, offline included | Interface, through `studio/back` | IndexedDB, in the browser | The REA state, rebuilt by replaying its journal |
| `gateway` | The API of the engine: each operation is an MCP tool, an HTTP route and a subcommand. It checks a command with the same rules as `rules` before sending it, and computes the views | Interface | None | The REA state, folded from the whole journal when the process starts (the server, or each call of the command line), then from what it lacks at each reconnection, and the requests not answered yet |
| `tables/back` and its page | Showing the tables of the journal and what is still to be checked, read for the agent it was started for, and passing on the yes or the no of the person the proxy names. It asks nothing else of the gateway | None: a client of the gateway | None | Nothing |

The two libraries behind them hold no data: `message` defines the facts and
refuses one that violates the ontology, and `rea` folds a journal into the REA
state and computes the views and the checks from it.

## The life of one fact

1. An interface writes the fact as a `Requested` message. The browser writes
   it to IndexedDB first, so that nothing is lost offline; `studio/back`
   appends it to its file and forwards it.
2. The store appends it to its journal, then sends it to every other
   interface and to the processor that handles its kind.
3. The processor answers with the same message marked `Processed`, or
   `Error` with its reason. `ident` answers a completed identifier.
4. The store appends the answer and sends it to every interface, which shows
   the fact as accepted, or the reason it was refused.

A message is known by its identifier and its flow, so the same fact is in a
journal twice: once as requested, once as answered. Every service refuses a
message it already holds.

## When a service connects again

A service says what it is and which messages it already holds. The store
answers with the ones it lacks: all of them for an interface, those of its
kinds for a processor. Then:

- the browser, `studio/back` and the gateway send again the requests that
  got no answer;
- a processor answers the requests of its kinds still waiting;
- the gateway, which keeps no file, folds what it receives into the state it
  already holds. It is not rebuilt: after a store restored from an older
  file, it keeps what it had read until it restarts itself.

So the store gives again what it holds, and a service that lost its file
gets it back. Two things exist nowhere else than in the journal of the
service that wrote them. One is a request the store never received, entered
in an interface while the store was out of reach: it is sent again. The
other is an answer lost on its way from a processor to the store: the
processor holds it and says so when it connects again, so the store never
asks for it, and the request stays pending there (a known gap, in
`AGENTS.md`).

## Where a view is computed

Balances, schedules, stock, tax positions and margins are not stored
anywhere. The gateway computes them from its REA state when they are asked
for, with the `rea` library (`docs/adr/0017`). The commitments that the terms
of a contract create are computed the same way, never written.
