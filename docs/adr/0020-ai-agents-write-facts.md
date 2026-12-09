# 0020. An AI agent writes facts, under its own name

Date: 2026-12-09. Status: accepted.

## Context

Two ways exist to let an AI agent act on the books of a company. It can
propose, and a person validates each line before it counts. Or it can
write, like a colleague, and be corrected afterwards.

The journal already gives what makes the second way safe: nothing is ever
erased, each fact is dated, and a mistake is corrected by another fact
([ADR 0003](0003-journal-of-business-facts.md)).

## Decision

An AI agent writes facts directly, through the same gateway and the same
checks as a person ([ADR 0011](0011-gateway-api-mcp-cli.md)). Each fact
carries the REA agent that wrote it ([ADR 0012](0012-users-as-agents.md)).
A wrong fact is corrected by a cancellation fact, never by a rewrite.

## Consequences

What an AI agent did can be listed, dated and undone, fact by fact.

Proposing first and validating later is not ruled out. It will come as a
general notion, the life cycle of an entity (proposed, validated,
cancelled), usable for a contract awaiting signature as well as for a line
suggested by an AI agent, and not as a special case for AI.
