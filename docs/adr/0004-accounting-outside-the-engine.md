# 0004. General accounting stays outside the engine

Date: 2026-11-03. Status: accepted.

## Context

In theory REA can derive accounting entries from events. A client usually
keeps its books in a dedicated tool, with its accounting firm, and does
not want to change.

## Decision

Bazalt is for management and steering: commitments, stock, margins, cash
forecast, traceability. The legal ledger stays in the client's accounting
tool. The link goes through a connector, outside the engine.

## Consequences

The engine contains no accounting tool name. It exposes what a connector
needs to export invoices and import payments.
