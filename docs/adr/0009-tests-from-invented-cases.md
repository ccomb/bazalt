# 0009. Tests are invented cases, inspired by real clients

Date: 2026-11-04. Status: accepted.

## Context

No real client configuration enters this repository
([ADR 0007](0007-configuration-in-the-journal.md)). The examples in
Hruby's book are tied to its source code and are not generic enough to
serve as tests as they are.

## Decision

Each test is a journal (configuration facts, then business facts) with,
as output, the expected states (balances, claims, reservations, due dates)
and the expected refusals, each with its reason.

The cases are invented. They draw on real situations: a fruit importer
(multi-currency purchases, reserved stock, cash schedule), a members'
association (membership, fees from a scale, matching of payments) and
cases from chapters 7 to 10 of the book (loan, purchase order, transport,
penalty). None reuses real data.

Each REA pattern of the checklist
([ADR 0006](0006-rea-coverage-through-cases.md)) is covered by at least
one case.
