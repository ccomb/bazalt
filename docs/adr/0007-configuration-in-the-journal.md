# 0007. The configuration lives in the journal

Date: 2026-11-03. Status: accepted.

## Context

Each client could have been described in a declarative file versioned in
git. But a journal of configuration facts is almost as readable as a
declarative file. It also allows changing the configuration while the
system runs, and it applies a single principle to everything.

## Decision

The configuration is a sequence of configuration facts ("resource type
defined", "identifier added to such type"), written to a journal like
business facts and validated the same way by the engine.

The journal follows these rules:

- each line records an action, not a result, and replaying derives
  everything else again;
- each line carries a format version;
- replaying stops, instead of carrying on silently, if a recomputed
  identifier differs from the one that was written;
- a truncated last line has an explicit rule.

There is only one journal: configuration facts and business facts follow
each other in order of arrival. Each business fact is validated against
the configuration in force when it is written, and the system can be
rebuilt as it was at any date.

A type already in use is never deleted nor made incompatible: it can only
be closed (no new facts) or given an optional field. Any other change is
refused with its reason.

A real client's configuration is never committed to this repository, only
to that client's own repository.

## Consequences

See [ADR 0009](0009-tests-from-invented-cases.md) for tests.
