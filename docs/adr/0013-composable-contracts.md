# 0013. Contracts are made of building blocks

Date: 2026-11-04. Status: accepted.

## Context

The Modelyz design notes consider Peyton Jones's composable contracts: a
contract is a combination of building blocks that produces commitments
according to the date and to observations.

## Decision

The rule language includes a small set of contract blocks ("at such
date", "if such observation", "give", "receive"), just enough to express
payment terms ("40 % on order, 60 % 60 days after arrival at the port"),
announced volumes and penalties. The language is pure, total and checked
on load: adding euros to kilos of mango is refused.

A block is added when a use case requires it.
