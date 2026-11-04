# 0003. The journal records validated business facts

Date: 2026-11-04. Status: accepted.

## Context

The current journal records data changes (`AddedEvent`,
`ChangedResource`, `RemovedCommitment`). Nothing prevents writing an
inconsistent state into it, for example a payment that fulfils a
commitment that does not exist. Yet interfaces must be able to write
offline ([ADR 0001](0001-ontology-and-capabilities.md)).

## Decision

The journal records business facts: "commitment made", "event occurred,
fulfilling such commitment", "reservation released". Validation happens
in two stages.

1. **In the `message` types**: everything that depends on the message
   alone. A quantity always refers to a resource type, an event always has
   a provider and a receiver. A message that breaks these rules cannot be
   built, even offline.
2. **By a capability, at synchronization**: everything that depends on
   the rest of the journal. Does the fulfilled commitment exist? Is the
   stock already reserved? Is the type closed?

A refused fact comes back as `Error` with its reason, shown to the user.
Nothing is refused silently. Between two conflicting offline entries, the
first one to reach `store` wins.

## Consequences

Correcting a mistake is itself a fact (cancellation, reversal), never a
rewrite.
