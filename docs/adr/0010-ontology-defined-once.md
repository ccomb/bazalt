# 0010. The ontology is defined only once

Date: 2026-11-04. Status: accepted.

## Context

`message/src/Payload.hs` and `studio/front/src/Payload.elm` are copies
kept by hand. They have drifted apart: `Event` and `Resource` no longer
have the same fields on both sides, and an event created in the browser
probably no longer decodes on the Haskell side.

## Decision

The Haskell types of `message` are the only definition of the ontology.
The Elm types and their JSON decoders are generated from them (for example
with `elm-street` or `haskell-to-elm`), never written by hand.

## Consequences

An Elm interface cannot build a message that the Haskell side cannot
read. The choice of the generation tool remains open.
