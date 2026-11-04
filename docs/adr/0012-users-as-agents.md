# 0012. A user is an REA agent

Date: 2026-11-04. Status: accepted.

## Decision

Each user, human or AI agent, is an REA agent of the configuration. Their
rights are rules (*Policy*) of the configuration. Authentication stays
outside Bazalt, in front of it, in a proxy.

## Consequences

Each fact in the journal says which agent wrote it.
