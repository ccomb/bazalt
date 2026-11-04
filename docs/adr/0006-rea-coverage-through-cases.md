# 0006. REA coverage is proven by concrete cases

Date: 2026-11-03. Status: accepted.

## Decision

The checklist is the list of patterns in Hruby's book: those of chapter 2
(Group, Type, Commitment, Contract, Schedule, Policy, Linkage,
Responsibility, Custody) and those of chapter 5 (Identification,
Classification, Location, Posting, Account, Materialized Claim,
Reconciliation, Due Date, Description, Notification, Note, Value). See the
[glossary](../glossary.md).

Each pattern is validated by at least one concrete case, written as pure
configuration:

- invented cases, inspired by chapters 7 to 10 of the book (cash sale,
  loan, purchase order, transport, penalty…);
- invented cases, inspired by the first real clients, which set the order
  of priority. For example, the payment schedule of a fruit importer goes
  first through Commitment, Contract, Due Date, Materialized Claim and
  Reservation.

The engine is complete when it represents all these cases without any
client-specific code.

Every REA notion, even those the first clients do not need, gets a real or
imagined use case, described in business language before it is modelled.
A notion without a credible use case does not enter the ontology.
