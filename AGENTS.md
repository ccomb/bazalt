# AGENTS.md

Guidance for AI agents working in the Bazalt repository.

## What this is

Bazalt is an ERP engine based on the REA ontology (Resources, Events, Agents),
in Haskell and Elm (versions in `versions.env`), with no database — pure event sourcing
over append-only JSON-lines files, state rebuilt in memory. The goal: model any
organization by configuration alone, no business-specific code. The product
positioning: **AI builds the configuration from the ontology; the code never
changes.** Every AI action is a message in the event log — visible, dated,
attributed, reversible.

Bazalt is the AI-assisted revival, as a single monorepo without history, of
ideas first developed by hand in the `modelyz-*` repositories
(github.com/ccomb). Design references (REA notes, the Hruby patterns book,
a real-world test case) live in the unversioned parent workspace directory.

## Vision

Read `docs/` before any design change: `docs/adr/` records each decision and
its reason, `docs/glossary.md` defines the REA notions,
`docs/business-to-rea.md` maps business words to them,
`docs/services.md` draws the services with what each keeps, and
`docs/roadmap.md` gives the order of work.

- **No client notion in the code.** "Member", "mango purée" or "FOB incoterm"
  live only in configuration: types, identifiers, values, groups, rules. A
  client need that configuration cannot express is a gap in the REA
  ontology, filled by a general REA notion, never by a special case.
- **`message` is the ontology and its guardian.** It holds the REA types,
  their JSON codecs and the conversion of each message to its type. A message
  that violates the ontology cannot be built — this is what keeps a user or
  an AI agent from drifting into chaos.
- **Capabilities are optional services**, each a client of `store`, plugged
  in only when a solution needs them, so that no engine grows too big.
  `store` persists and orchestrates, `ident` assigns identifiers, `dumb` is
  the default processor and `rules` takes its place to check each fact
  against the journal; external connectors come next. Balances
  and other views are computed by a pure library, in the gateway
  (`docs/adr/0017`).
- **An interface where facts are entered offline is autonomous.** `studio`,
  and any client UI that must work without a connection, keep their own
  event store and resync on reconnect; an invoice entered offline gets its
  number from `ident` at that moment.
- **`studio` is the configuration tool**, enough to try a solution, not a
  client's final UI. A client works in one service, the same for every
  client: `tables`. What it reads there is tables, configuration over the
  views, in its own words (`docs/adr/0034`). There too, a person is to
  check what an assistant entered and to enter facts, through forms that
  are configuration over the operations (`docs/adr/0039`).
- **One journal** holds configuration facts and business facts in arrival
  order. Facts are validated in two stages: by the `message` types (always,
  offline included), then by a capability at sync time against the rest of
  the journal. A refused fact comes back as `Error` with its reason.
- **A currency is a resource type, not a unit.** "1 kg of potato" is the
  quantity 1 of the resource type "kg of potato"; links between resource
  types (exchange rates, catalogue prices, physical equivalences) are
  *Equivalences*.
- **No central agent, no absolute direction.** There is no "company that
  owns the ERP". An event records who provides and who receives; "in",
  "out", "sale" or "purchase" are derived for the agent looking at it, so
  the same facts serve every participant (`docs/adr/0015`).
- **No client name, and no real client configuration, anywhere in this
  repository** — neither in code, docs, tests nor commit messages. Each client
  gets its own private repository. Tests and doc examples are invented cases
  inspired by real ones ("a fruit importer", "a members' association").

## Monorepo layout

- `message/` — shared Haskell library: message and REA domain types. All services depend on it.
- `rea/` — pure Haskell library: folds the journal into the REA state and answers what the studio computes from it (who is in a scope, what an expression is worth, how an item is named). For these it is a port of `studio/front/src/State.elm` and of the modules around it: a change of behaviour on one side goes with the same change on the other. The views over exchanges (what falls due, what each agent owns and holds, what a deal cost and earned) exist only here, for the gateway to serve (`docs/adr/0017`): they are not to be ported to the studio. Neither is `Rea.Rules`, which says whether a fact may enter the journal (`docs/adr/0018`).
- `store/` — central event store and message router. WS server on **8081**. The only service the others connect to, but for the service of the tables, which asks the gateway.
- `studio/` — the configuration tool: `back/` (Haskell, HTTP + WS on **8080**, serves the SPA and relays browser ↔ store) and `front/` (Elm SPA).
- `ident/` — generates identifier sequences. Pure WS client of store.
- `dumb/` — default processor: marks as `Processed` every fact that is not about identifiers, so that each `Requested` message gets its answer. Pure WS client of store.
- `rules/` — the processor that checks: it folds the journal into the REA state and answers each request `Processed`, or `Error` with the sentence of `Rea.Rules` that says what to correct (`docs/adr/0018`). It takes the place of `dumb`: a solution runs one or the other, never both. Pure WS client of store.
- `gateway/` — the API of the engine: one registry of operations, each served as an MCP tool and as an HTTP route, on **8082**, and called from its command line. An interface of the store, with no journal of its own.
- `tables/` — the service a client works in (`docs/adr/0034`, `docs/adr/0039`): `back/` (Haskell, HTTP on **8083**) and `front/` (Elm page). It lists the tables of the journal, shows one, and shows what an assistant entered, read for the agent it was started for; a person says yes or no there to what was entered. A client of the gateway, with no journal: the two answers are all it writes.
- `gen-elm/` — generates the studio's Elm ontology from the types of `message`, and the fixtures of the Haskell to Elm round trip.
- `docs/` — design decisions, glossaries and roadmap.
- `skills/` — what an AI agent follows to do a whole job with the engine, one folder per skill with its `SKILL.md`.

## Commands

```bash
./build.sh                    # build everything into build/ (cabal build all + install)
BAZALT_OPT_LEVEL=0 ./gen-cabal-config.sh       # choose the level of the cabal commands that follow
cabal build store             # any single package, from the root
cabal test all                # every test suite; the store's one runs its server on a free port
./lint.sh                     # hlint, then the ban on partial functions
fourmolu --mode check $(git ls-files '*.hs')   # Haskell format check; -i formats in place
elm-format --validate studio/front/src tables/front/src tables/front/tests   # Elm format check; --yes formats in place
<svc>/rundev.sh               # run one service against ./data/messagestore.txt
studio/rundev.sh              # build front + back, then run studio on :8080
gateway/rundev.sh             # run the gateway on :8082; needs BAZALT_GATEWAY_TOKEN
tables/rundev.sh --agent <id> # build the page, then show the tables of that agent on :8083; same token
cabal run -v0 gateway -- list # the operations; describe <operation>, then call <operation> '<json>'
studio/front/rundev.sh        # Elm live-reload via elm-go on :8080
studio/front/review.sh        # elm-review --fix-all
studio/front/test.sh          # the studio's tests (elm-test)
tables/front/test.sh          # the tests of the page of the tables (elm-test)
gen-elm/check.sh              # generated Elm matches the Haskell types, studio compiles
gen-elm/roundtrip.sh          # random messages survive Haskell → Elm → Haskell
./build.docker.sh             # docker image (two-stage, COPY of local sources)
./run.compose.sh              # docker compose up with docker-compose.local.yml
```

**Optimization level.** No `.cabal` file sets one: `gen-cabal-config.sh`
writes it, with the compiler, into the gitignored `cabal.project.local`, from
`BAZALT_OPT_LEVEL`; the header of the script says which level suits which
build. The file stays until the next generation, so every later `cabal`
command uses the same level.
Before any generation, `cabal` uses the `ghc` it finds on the path and its own
default level.

**Tool versions** are written once, in `versions.env`, and read from there by
the scripts, the Docker build and CI. `update-hackage-index.sh` holds the
Hackage index at a Monday, the same from one Tuesday to the next, so that every build of the
week resolves the same dependencies.

**Continuous integration** (`.github/workflows/`) runs the checks above on
every pull request, with the build at level 0 and its warnings refused
(`cabal build all --ghc-options=-Werror`). Run them before pushing.

Two hand-maintained knobs in `studio/front/build.sh`:
- `APPVERSION` — the build refuses if `studio/CHANGELOG.md` has no matching `## version N --` entry.
- `IDBVERSION` — **bump whenever any message JSON format changes**; it wipes the browser's IndexedDB store on upgrade.

## Architecture

```
browser (Elm + IndexedDB)
   ⇅ ws :8080
studio/back  ── ws :8081 ──►  store  ◄── ident
(HTTP :8080 serves SPA)        ▲  ▲───── dumb, or rules
                               │
MCP client, HTTP client ──► gateway (HTTP :8082)
                               ▲
browser ── HTTP :8083 ──►  tables/back
```

Everything is JSON over WebSockets. Three levels of event sourcing: IndexedDB
in the browser, one append-only JSON-lines file per service
(`data/messagestore.txt`), and the store's file as the global source of truth.
Each process boots by folding its whole file into an in-memory `State`.

**Message model** (`message/src/`): `Message = Metadata + Payload`. `Metadata`
carries `uuid`, `when`, `flow` (`Requested | Processed | Error`), `author`
(the REA agent that wrote the fact, when the interface knows it), `status`
(the status an event, a commitment or a contract is born with, `docs/adr/0035`) and `from`, a
*visit trail* of services (creator = head, appended at each hop). Identity is `MessageId = (uuid, flow)`: the same uuid
legitimately appears twice, once `Requested` and once `Processed`; every
service deduplicates against its `Set MessageId`. `Payload` has one
constructor per kind of fact (`{"what": …, "load": …}` in JSON): the seven
REA entities, their seven `*Type` twins (self-parented hierarchies), and what
describes or links them. The list is `message/src/Payload.hs`.
A `PayloadKind` is the name of a payload constructor: it only comes from
`kindOf` or `allKinds`, so it cannot name a payload that does not exist.

**Roles**: a connection says what it is in its `InitiatedConnection`
handshake, whose load is a `Connection {lastMessageTime, uuids, role}`. A
`Role` is `Interface`, a place where facts are entered and shown (the
browser, `studio/back`, a gateway), or `Processor kinds`, a capability and
the kinds it handles (`ident` announces `Ident.Kinds.identifierKinds`, `dumb`
or `rules` every other kind of fact). The store routes on the role alone, never on a
service name: plugging in a service changes nothing in the store's code or
routing. Its name must still exist in the `Service` type of `message`: every
visit trail is decoded against that closed type, so a message from a service
it does not name is refused.

**Lifecycle of one user action**: the browser wraps a payload as `Requested`
with `from=[Front]`, writes it to IndexedDB *first*, then sends over WS →
studio writes it to its file, passes it on to the other browsers and forwards
it → store appends, dedups, and routes (`store/src/Routing.hs`): to every
interface, and to the processors that handle its kind → the processor
answers `Processed`, or `Error` with its reason → store sends the answer to
every interface → studio → all connected browsers fold it into their state,
or show the reason of the refusal. An interface receives every new message
whatever its flow, a processor only requests, and nobody receives its own
message back. `pending` in each service = the requests seen and not yet
answered, by uuid (`Message.trackPending`); `Message.oldestFirst` gives them
in the order they were made.

**Sync on (re)connect**: a client sends its `InitiatedConnection`; the server
registers its role and replies with the journal messages it lacks (all of
them for an interface, those of its kinds, whatever their flow, for a
processor, which rebuilds its state from them), then a `Processed`
`InitiatedConnection` as terminator. Deduplication is entirely by uuid set.
The browser and the studio replay their unanswered requests after every
reconnect, oldest first. A processor only records what the store sends
during the sync, where a past request comes before its answer; at the
terminator it answers the requests of its kinds still waiting (`dumb` and
`ident` oldest first, `rules` in the order the store sent them, see below),
then each new request as it arrives. Reconnects back off exponentially.

**Elm app** (`studio/front/src/`): elm-spa routes (`Route.elm`: List/Add/Edit/View
pages for every entity and type), elm-ui only (no HTML/CSS). All browser IO
goes through ports whose JS lives inline in `src/index.html` (IndexedDB,
WebSocket, crypto seeds for client-side UUIDs). `State.elm` holds the
aggregated REA state; `State.replay` rebuilds it from the
entire IndexedDB log on every batch received: it folds each message with
`State.aggregate`, except the requests the engine refused. Display is
configuration-driven: `Configuration/Zone.elm` maps identifier fragments to
display zones per `Scope` — this is how the UI adapts to a modeled business
without code.

**Invariant to protect**: the ontology is defined once, in `message`
(`docs/adr/0010`). The Elm types and JSON codecs under
`studio/front/generated/Ontology/` are generated from it: change the Haskell
types, then run `cabal run exe:bazalt-gen-elm -- studio/front/generated`, and
commit the result. Never edit `generated/` by hand; only
`studio/front/src/Ontology/Prim.elm` (instants and rationals) is hand-written.
Bump `IDBVERSION` whenever the JSON changes.

**Gateway** (`gateway/`): an interface of the store that keeps no journal.
At each connection it asks the store for what it lacks and folds it with
`Rea.State.record`; a query reads that state. A command gives facts, sent as
`Requested` messages one at a time, each after the answer to the one before,
and nothing is sent after a fact that was refused. A request with no answer
in time is reported as pending, the rest of its command follows without
waiting, and what is still pending is sent again at the next connection. Before
anything is sent, every fact of a command must survive its own JSON round
trip (`Gateway.Engine`): the decoders of `message` refuse some values its
types let a program build. Every request carries the token held in
`BAZALT_GATEWAY_TOKEN`. The proxy in front names the agent that makes the
request, by its identifier, in the header `X-Bazalt-Agent`: it becomes the
`author` of the facts written. Whoever reaches the gateway with the token can
write as any agent, so it listens on localhost unless `--host` says
otherwise. The proxy can also say, in the header `X-Bazalt-Status`, that what
this agent enters is `proposed` or `auto` (`docs/adr/0035`): each message
of its request carries that status, and an event, a commitment or a
contract it adds is born with it. Written again otherwise by such a message, an
item takes its status, so that a person checks it again, unless that would change
whether it counts. Every query reads the state without what
is proposed or cancelled (`Rea.Status.counted`); a command decides on that
state and what its input names, with everything that waits for a yes when
its caller enters as proposed. `read_table` is given the whole state:
`Rea.Table.sheet` leaves out what does not count, but for a table of
follow-ups made with `proposed_too`, which also shows the commitments
that wait, each computed as if it counted alone and kept out of the
totals. And `validate_item`, `cancel_item` and
`list_statuses` read the whole state, as `list_groups` does to say how many items of a group count and how many wait. Adding an operation is writing one value and listing it in
`Gateway.Catalogue`: the MCP tool, the route, the OpenAPI document and the
subcommand follow. The command line (`Gateway.Cli`) is the gateway's own
program run for one call: `call <operation>` reads the journal from the
store, executes the operation as a request would, prints the same JSON and
exits; it carries no token, since it speaks to the store and not to the
gateway that serves. Each call is an interface of its own: its commands are
not decided after those of another call or of the gateway that serves, so
two of them at the same moment can each replace what the other wrote, and a
call that ends without its answer does not send again.
An operation is one gesture of a business, said with numbers, days and
identifiers: it writes the facts itself, and its description is all a
language model knows of it. The modules under `Gateway/Catalogue/` gather
them by what they do; the two invented cases are entered through them in
`gateway/test/`. `write_facts` stays for what no operation says yet.

**Service of the tables** (`tables/`): it shows the tables (`docs/adr/0034`),
and what is to be checked, for a person to say yes or no to (`docs/adr/0039`).
Its server serves the page with its program and its stylesheet, and passes on
what `list_tables`, `read_table` and `list_statuses` of the gateway answer:
the list of the tables, one table, and what is to be checked. It calls them
with the token of `BAZALT_GATEWAY_TOKEN`, which never reaches the browser, and
for the agent given at start-up with `--agent`: the browser names a table, the
contract to read it with when a row opened it and the day to read it as of,
and nothing else. It writes two things, `validate_item` and `cancel_item`, for
the item the browser names and the agent the proxy in front of it names in
`X-Bazalt-Agent`: a request that names no one can only read. It passes
`X-Bazalt-Status` on too, by which the gateway refuses the answer of an
assistant. No other operation of the gateway can be reached through it
(`Tables.Ask`). An answer is a `PUT`, which a browser never sends for the page
of another site: a new thing to write keeps to a method or a header a form
cannot send. It passes on the gateway's answer as it is, refusals included,
but for a token the gateway refuses, which it reports as its own failure, and
the page adds nothing up. The JSON of a table is the gateway's own, not a type
of `message`: the decoders of the page are written by hand, and tested on
answers a gateway gave: an agent that changes the answer of `read_table`, of
`list_tables` or of `list_statuses` changes them too. Whoever reaches the
service reads every table of its agent, and answers as any agent it names, so
it listens on localhost unless `--host` says otherwise: only the proxy is to
reach it, and the proxy replaces the name and the status a browser sends. A
table that follows the contract given when it is read (`needs_contract` in
`list_tables`) is in no menu: it is opened from a row of a table that says it
opens it (`opens`), with the contract of that row: the address of the page
then names the table and the contract, and the answer names the contract too:
it is the title of the page. What is to be checked has an address of its own,
`#to-check`, gathered by contract, and no day: a status has none. An item says
what is to be refused before it (`held_by`, `Rea.Rules.holding`), and has no
button for a no until then. The page reads the list again after each answer;
what got one leaves it, so only the gateway takes an answer back.
The page is written in `Html` with the classes of Bulma, kept in
`tables/front/vendor/` with its licence; `build.sh` joins it to
`src/style.css`, which only adds what Bulma lacks and takes every colour from
Bulma's variables, so that the page follows the dark mode of the system. What
the page draws from the values (the unit a column shares, the column that
only repeats the title of its groups, the decimals that line amounts up, the
rows searched and sorted) is in `Column.elm` and `Arrange.elm`, which know no
column by its name. The first page shows every table at a glance: it reads
them all at once. While a search leaves rows out, no total is shown, since
the page adds nothing up.
The day the tables are read as of, when it is not today, is in the address
of the page after its `?`: a link to a table names only what follows the
`#`, so the day stays from one table to the next. So is the language, once
its reader chose one in the menu: until then it is that of the browser. The words the page says
by itself are in `Words.elm`, one value per language, so that none can lack
a word: write no sentence elsewhere in the page. The names and the headings
come from the journal, and the sentences of the gateway and of the server of the
page are in English only.

**What `rules` checks**: each fact against the state of the facts accepted
before it, in the order the store received them, without the events, the
commitments and the contracts that are proposed or cancelled, except those
the fact names itself, and all that waits for a yes when the fact is
entered as proposed (`docs/adr/0035`). A status that makes an item count
is checked as the entry of that item, one that stops it counting as taking
it back. A message entered as proposed is refused when its fact would
change what counts. `docs/adr/0018` says what
is checked; `Rea.Rules.judge` has one case per kind of fact, and each reason
to refuse is a constructor of `Refusal` with its sentence. Taking an item
back is a bare removal, in `remove_item` as in the studio: an event leaves
with what it fulfils and the processes it belongs to, and a resource type
with its equivalences, as `Rea.State.apply` drops them. `unassign_event`
takes one fulfilment back, and `remove_term` one term of a contract type, as
`end_term` says its last day: both are refused while an event fulfils a
commitment they would undo. A tax entered in one gesture with `add_tax`
is three terms that stay together: it is said again whole, and ended or
taken back whole by any of its terms. A term said again with `replaces`, in the
operation that added it, keeps its identifier, and what it created keeps
its own. No operation
and no page takes an equivalence back. A commitment or a
process stays until the events that fulfil it or belong to it are taken
back. A correction that leaves a commitment fulfilled beyond its new promise
is not refused: a view lists it (`docs/adr/0023`). After an outage, `rules`
answers the waiting requests in the order the store sent them, not by their
time: a fact is checked against those the store received before it, and the
clocks of two interfaces do not say which of their facts came first. Within
one action, the studio and the gateway date each fact just after the one
before and send them in that order.

**The gateway checks first** (`docs/adr/0018`): before it sends the facts
of a command it runs the same `Rea.Rules.check` on each, against what the
facts before it make, and refuses the whole command when one fails: nothing
is written, whether `rules` or `dumb` answers at the store. `rules` still
has the last word there: a fact another interface sent meanwhile can make it
refuse what the gateway let through, and that command is then half written.
The author of a fact is checked too: a journal starts with facts written by
no one (a request without `X-Bazalt-Agent`, or the studio), up to its first
agent.

**Known gap**: `rules` does not check identifiers (they go to `ident`, which
checks nothing of this kind), values, configurations or what is put in a
group, nor what an expression or a scope outside a type names. An item that
only a scope or an expression names can still be removed. A resource entered again
under another type, or a resource type moved under another one, is not
checked against what the events that fulfil a commitment moved. A
commitment a term created is kept while an event fulfils it against the
facts that change an item, a type, a contract or a rate
(`docs/adr/0023`), not against what a computed quantity reads: a value, a
group link, a group or a group type. A figure corrected to nothing, or
the group that carries it moved under another type, can still undo one. An event can be assigned
to commitments for more than it moved: a view that values it reports it.

**Known gap**: an agent has one type, with no date. A term that creates a
commitment for some agents only (`docs/adr/0032`) reads the type the agent
has now: an agent that changes type moves the commitments of its past
exchanges, unless an event already fulfils one of them.

**Known gap**: the studio keeps one value per name and per item, the one
that holds from the latest instant, applies each group link as it arrives,
and computes with both whatever the day. Only the `rea` library reads the
values and the groups of the day a quantity was agreed on
(`docs/adr/0028`, `docs/adr/0029`). A commitment entered in the studio is
written as agreed on the day it is due, so it reads those of that day,
until its page says another day. The
studio writes group links that hold from the beginning: removing there a
link that holds from a day is refused by `rules`, and changes nothing in the
journal's state under `dumb`, where the studio shows it gone.

**Known gap**: the event type of a sale read from a table of groups
(`docs/adr/0037`) is written once. A table, a country or who kept
a lot, corrected afterwards, does not move the sales already entered, and
no view lists them. The studio does not read the table.

**Known gap**: a figure can be a day (`docs/adr/0038`), which only the view
`figures` reads as one. No formula computes with it, no table shows it, and
the studio shows it as text that is not a number.

**Known gap**: the studio corrects and removes the terms of a contract type
one at a time. It does not know which three terms `add_tax` entered as one
tax, so it can give one of them another rate than the two others, or
remove one and leave the two others, where `add_tax` and `remove_term` keep
the three together. `rules` still refuses what would undo a commitment an
event fulfils, and nothing else of it.

**Known gap**: the studio counts every item whatever its status
(`docs/adr/0035`), and writes no status. A cost already split is not split
again when an event that moved a lot is validated or cancelled afterwards.
A status has no day: a table read as of a past day uses the status of
today. What an assistant that enters as auto changes around an item (a
figure, a group, what it fulfils, its removal) counts at once and is listed
nowhere to be checked. The command line of the gateway cannot enter as proposed or auto. An
agent whose entries are proposed can enter a resource, an agent, a
process or a group, which have no status and count at once, but cannot give one a
figure or put it in a group, nor name the first item of a kind, which sets
up how that kind is shown.

**Known gap**: the gateway cannot write while the store is out of reach: it
refuses, and keeps nothing to send later (`docs/adr/0039` accepts it for the
service a client works in).

**Known gap**: a kind must be announced by one processor only. The store
sends a request to every processor that handles its kind and keeps every
answer it gets, so two processors that disagree leave one request with two
answers. `dumb` takes its kinds from the ontology, not from what the other
connected processors announce, and `rules` announces the same kinds: with
both running, every request gets two answers.

**Known gap**: an answer lost on its way from a processor to the store is
not sent again. The processor holds it and says so when it connects again,
so nothing tells either side that the store lacks it, and the request stays
pending.

## Engineering rules

### Code safety (Haskell & Elm)
- **Make impossible states impossible** — use the type system.
- **Name domain values with their own type, not a bare primitive.** When a `Text`/`String`/`Int` carries domain meaning that crosses more than one signature — identifiers, uuids, units, amounts — wrap it in a `newtype` (Haskell) or opaque type (Elm), with a smart constructor where validation applies. Two guard-rails: don't wrap values that never leave a single expression (boilerplate ≠ safety), and when a comment is *enumerating* the valid strings, reach for a **sum type**, not a newtype.
- **No wildcard patterns on sum types** — exhaustive matches only. They hide incomplete matches from the compiler (applies to both Haskell and Elm).
- **No runtime crashes**: never use `error`, `throw`, `undefined`, or partial functions (`head`, `fromJust`). Functions that can fail must return `Either Text a` or `Maybe a`, never crash.
- **No silent errors or silent misbehaviour**: never return zero, empty, or a fallback value when a lookup fails or data is missing. Surface it — a value that silently undercounts is worse than a clear failure.
- Builds are warning-clean, and CI refuses a warning (`-Werror`). The flags live in the `common warnings` stanza of each `.cabal` file; fix a warning, never silence it with a pragma.

### Code style
- Prefer short point-free style over explicit case pattern matching.
- Don't overload functions or write diagonal code (deeply nested, staircase-shaped logic). Extract, share and reuse relevant abstractions.
- **Pure domain, effectful edges**.
- Avoid long function signatures — split the function or gather arguments in a product type.
- Each type should have a sensible domain or technical meaning.
- Use advanced Haskell/Elm patterns when they improve expressivity and reduce line count.

### Design philosophy
- Think like "Out Of The Tar Pit": most complexity is accidental. Minimize mutable state, keep logic declarative, separate state / control / computation.
- Simplicity: perfection = nothing left to remove. Avoid over-engineering and cognitive load.
- **Pre-1.0: no backward-compatibility obligation** — keep wire formats and APIs clean rather than carrying cruft (bump `IDBVERSION` when the JSON changes).
- Use language servers for fast diagnostics (HLS for Haskell). Fix a diagnostic the moment you see it, even a pre-existing one — a separate small commit keeps it out of your feature's scope.

### Formatting
- Haskell is formatted with `fourmolu` (style in `fourmolu.yaml`) and linted with `hlint` (baselines in `.hlint.yaml`), both at the version written in `versions.env`. Don't hand-format.
- Partial functions are banned outside the tests by `.hlint-partials.yaml`: fix the site, or baseline it there with what makes it safe.
- Run `git config core.hooksPath .githooks` once per clone: each commit then formats its staged Haskell files with `fourmolu`.
- Elm is formatted with `elm-format`, at the version written in `versions.env`: the generator of `studio/front/generated` runs it, so another version can make the committed ontology look stale.

### Commits & PRs
- NEVER use `git add -A` — always add specific files explicitly.
- **Keep commit messages tight**: explain *why* the change was made and any non-obvious technical choices; don't restate the diff. Subject line + a few short paragraphs max.
- **Atomic commits — one subject per commit.** If the message needs "and also", split it.
- One PR = one subject. The PR description explains the why and the final state, not every commit.

### Documentation
- **Re-read this file + README before each PR.** Update them when: (a) you hit a statement contradicting the code, (b) a new convention appears, (c) a command or the topology changes. NON-trigger: adding a module or page that follows the stated conventions — the rules cover it, no list to grow.
- Never write hand-maintained counts or enumerations the code already knows — state the naming rule and point at the code.

### Privacy
- `data/` directories contain event logs that may hold real personal data. They are gitignored and must never be committed, copied into the repo, or pasted into issues/PRs.
