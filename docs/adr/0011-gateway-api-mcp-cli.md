# 0011. One gateway for the API, MCP and the command line

Date: 2026-11-04. Status: accepted.

## Decision

A gateway service, a client of `store` like `studio/back`, exposes an HTTP
API and an MCP server, both derived from a single registry of operations.
A command line, or a REPL, goes through the same gateway and lets one
enter a configuration step by step.

## Consequences

An AI agent and a human at the keyboard take the same path, and each of
their messages is validated by the ontology.
