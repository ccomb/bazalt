# 0010. The ontology is defined only once

Date: 2026-11-04. Status: accepted.

## Context

`message/src/Payload.hs` and `studio/front/src/Payload.elm` are copies
kept by hand. They have drifted apart: `Event` and `Resource` no longer
have the same fields on both sides, and an event created in the browser
probably no longer decodes on the Haskell side.

## Decision

The Haskell types of `message` are the only definition of the ontology.
The Elm types and their JSON codecs are generated from them, never written
by hand.

The chosen tool is `haskell-to-elm` (0.3.2.0). It produces codecs that
follow the `aeson.Options` of the Haskell side: the JSON format stays the
one the services already write to their journals. `elm-street` would have
imposed its own format, and so changed the JSON of every service to please
the generator.

The generator (`gen-elm/`) writes the `Ontology.*` modules to
`studio/front/generated/`, which is versioned. Only `Ontology.Prim` is
written by hand: it gives the JSON shape of instants (a number of seconds)
and rationals (a numerator and a denominator), as `aeson` writes them.

## Consequences

An Elm interface cannot build a message that the Haskell side cannot
read. Two scripts check it: `gen-elm/check.sh` refuses generated code that
no longer matches the Haskell types (the studio build runs it), and
`gen-elm/roundtrip.sh` sends thousands of random messages from Haskell to
Elm and back to Haskell.

Where the hand-written Elm model was the richer one (the distinction
between an entity and an entity type, the shape of deep links), the
Haskell side adopted it first: a single definition does not mean the
Haskell side was always right.
