# 0005. One instance per client

Date: 2026-11-03. Status: accepted.

## Decision

Each client has its own process and its own journal. The engine does not
handle several clients in the same storage.

## Reason

It is the simplest. Each client's data is isolated by construction, and it
fits storage in append-only files.
