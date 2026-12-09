# 0018. A rules capability validates each fact against the journal

Date: 2026-12-09. Status: accepted. Applies [ADR 0003](0003-journal-of-business-facts.md).

## Context

ADR 0003 validates a fact in two stages: by the `message` types, then "by
a capability, at synchronization", for everything that depends on the rest
of the journal. Only the first stage existed. `dumb` answered `Processed`
to every message without looking at it, so a payment could fulfil a
commitment that does not exist.

## Decision

A capability, `rules`, takes the place of `dumb` in a solution that wants
its facts checked. It folds the journal into the REA state with the `rea`
library ([ADR 0017](0017-views-in-the-gateway.md)) and, for each
`Requested` fact, answers `Processed`, or `Error` with a reason written
for the person or the AI agent who has to correct it.

It checks what the types cannot: that everything a fact points at exists
and is of the right kind, that the participants and the resource of an
event or a commitment are within the scopes of its type, that an event
fulfils a commitment with what it promises and for no more than it
promises, that an item still in use is not removed.

A fact is checked against the state made of the facts already accepted, in
the order `store` received them: between two conflicting entries, the
first one wins (ADR 0003).

The gateway runs the same check before it sends anything, so that a
command made of several facts is normally refused as a whole rather than
half written. This is not a guarantee: another interface may write in
between, and the answer of `rules` remains the one that counts. The
gateway then tells the caller which facts were accepted and which were
refused, and the caller cancels what should not stay.

`dumb` stays the default processor of a solution that plugs no rules in.

## Consequences

The check is one pure function of the `rea` library, `State -> Payload ->
Either Refusal ()`, tested by journals with their expected refusals
([ADR 0009](0009-tests-from-invented-cases.md)).

Each service announces at connection the kinds of messages it handles
([ADR 0001](0001-ontology-and-capabilities.md)), so that plugging `rules`
in place of `dumb` changes nothing in `store`.

Identifier facts go to `ident`, which assigns numbers and checks nothing
else: an identifier given to an item that does not exist is not refused
yet.

A command whose facts must all be accepted or all refused would need one
journal entry carrying several facts. It will be added if partial
refusals turn out to happen in practice.
