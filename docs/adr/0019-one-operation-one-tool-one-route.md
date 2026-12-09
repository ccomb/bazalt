# 0019. One operation is one MCP tool, one HTTP route and one command

Date: 2026-12-09. Status: accepted. Refines [ADR 0011](0011-gateway-api-mcp-cli.md).

## Context

ADR 0011 derives the HTTP API and the MCP server "from a single registry
of operations". The engine this design is taken from kept three things by
hand for each operation: the entry of the registry, the HTTP route and the
reading of the arguments. A test had to pin the differences that crept in
between them.

A message of the ontology is also awkward to write for an AI agent: a
quantity is a formula tree, an item is named through an identifier fact,
and every identifier of the journal has to be drawn by the caller.

## Decision

An operation is one Haskell value: a name, a description written for a
model, an input type, an output type and a pure function. Everything else
follows from it by construction:

- the MCP tool, with the JSON Schema of its input;
- the route `POST /api/v1/<operation>`, and its entry in the OpenAPI
  document;
- later, the subcommand of the command line.

There are two kinds of operations. A query is a function of the REA state.
A command is a function of the REA state that returns the facts to write:
it writes nothing itself. The gateway draws the identifiers, checks the
facts ([ADR 0018](0018-rules-capability.md)), sends them to `store` and
waits for the answer of each.

The input of an operation is made for a caller, not copied from the
journal: an item is designated by its identifier or by its name, a
quantity is a number, a name is given with the item it names. An operation
that takes raw messages stays available, so that anything the studio can
write can be written through the API.

The gateway is protected by one shared token. The caller is an REA agent
([ADR 0012](0012-users-as-agents.md)): the proxy in front of Bazalt
authenticates each caller and puts its identifier in a header. The token
is the secret of that proxy. A caller given the token itself can write
under any name: this is acceptable only where one person runs the whole
instance.

## Consequences

The tool, the route and the documentation of an operation cannot disagree,
since none of them is written.

The operations, being pure, are tested like the rest: an invented case is
a list of calls, and the expected views.

## Amendment of 2026-12-09: the command line

The command line is there: `list`, `describe <operation>` and
`call <operation>`, subcommands of the gateway's own program, read from the
same registry.

A call does not go through the gateway that serves. It is the same program
run for one request: it reads the journal from the store, executes the
operation as a request would, and exits. ADR 0011 had the command line "go
through the same gateway": it does, as code, and not as a client of the
served one.

So a call carries no token, and `--as` names the agent who asks on the
caller's word, where the proxy in front of the served gateway names it. The
store has no access control of its own: whoever can reach it can already
write as any agent. The command line therefore belongs where the store can
be reached, and the HTTP API everywhere else.

Each call is an interface of its own. The gateway that serves decides its
commands one after the other, and sends again what got no answer; a call
does neither with what another process writes, and ends with its request.
