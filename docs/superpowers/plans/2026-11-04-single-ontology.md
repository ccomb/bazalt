# A single definition of the ontology: implementation plan

> **For agents:** required sub-skill: superpowers:subagent-driven-development
> (recommended) or superpowers:executing-plans, task by task. Steps use
> checkboxes (`- [ ]`).

**Goal:** the Elm types and their JSON codecs are generated from the Haskell
types of `message`, and are never written by hand again.

**Architecture:** a new `gen-elm/` package (executable `bazalt-gen-elm`)
depends on `bazalt-message` and `haskell-to-elm`. In orphan instances, it
declares how each `message` type is written in Elm. It produces
`studio/front/generated/Ontology/**.elm`, with codecs modelled on the
`aeson.Options` used on the Haskell side. `message` does not depend on
`haskell-to-elm`. The JSON options are defined once, in `message/src/Json.hs`,
and read both by the Haskell instances and by the generator.

**Stack:** GHC 9.12.4, Elm 0.19.2, `haskell-to-elm` 0.3.2.0, `elm-syntax`
0.3.3.0, `generics-sop`, hspec and QuickCheck for the Haskell tests, Node for
the round-trip test between the two languages.

**Specification:** `docs/adr/0010-ontology-defined-once.md`, step 1 of
`docs/roadmap.md`.

## Global constraints

- `-Wall` with no warnings; fourmolu 0.19.0.1 and hlint 3.5, with the repository configs; elm-format.
- No wildcard pattern on a sum type, no partial function, no silent error (see `AGENTS.md`).
- The generated Elm code is never edited by hand. It is committed, and a check fails if it differs from what the generator produces.
- Only the codecs of primitive types (UUID, instant, rational, set) are written by hand, in `studio/front/src/Ontology/Prim.elm`.
- No compatibility obligation before 1.0. The JSON format changes: `IDBVERSION` goes from 49 to 50 in `studio/front/build.sh`.
- No client name in the code, the tests, the docs or the commits.
- Never run `git add -A`: add files one by one. One subject per commit.
- Checked during preparation: `haskell-to-elm` 0.3.2.0 compiles with GHC 9.12.4 without forcing a version. The code it produces imports `Json.Decode.Pipeline` (Elm package `NoRedInk/elm-json-decode-pipeline`). It encodes sum types with the `tag`/`contents` keys of `aeson.defaultOptions`, or with the options passed to it.

## Review focus points

1. **Unreadable journal at startup**: a journal in the old format, or with a corrupted line, must stop the service and report the number of the faulty line. Today, `readMessages` returns `[]` and the service restarts empty without saying anything. Test in task 2.
2. **Dates**: on the Haskell side, `POSIXTime` is encoded in seconds, but the browser sends milliseconds, which are read back as seconds. An instant created in the browser must make the round trip to the millisecond. Test in task 5.
3. **Error reason**: in Haskell, `MessageFlow.Error` carries a `Text`, but not in Elm today. Once the types are generated, the reason must be displayed in the studio, not lost. Test in task 6.
4. **Deep nesting**: a `Scope` or an `Expression` nested 50 levels deep must decode in Elm as in Haskell. Test in task 5.
5. **Unknown tag**: a message whose tag matches no constructor (sent by a newer service, for example) must be reported in the studio, not ignored. Test in task 6.

---

### Task 1: JSON round-trip tests on the Haskell side, which prove the `Scope` bug

**Files:**
- Modify: `message/bazalt-message.cabal` (test suite: hspec, QuickCheck, quickcheck-instances, generic-arbitrary)
- Replace: `message/test/Main.hs`
- Create: `message/test/Arbitrary.hs` (orphan `Arbitrary` instances for all `message` types)
- Create: `message/test/RoundTripSpec.hs`

**Interfaces:**
- Produces: `Arbitrary` for `Message`, `Payload` and all their fields. Recursive types (`Scope`, `Expression`) have their depth bounded with `sized`, and all the others go through `genericArbitrary`. The `POSIXTime` instances only draw instants to the millisecond (the resolution of the domain), and the `Rational` ones stay between −2^53 and 2^53. Task 5 reuses these instances.

- [ ] **Step 1: write the failing tests**

```haskell
spec :: Spec
spec = describe "JSON round trip" $ do
    it "Scope And keeps its second operand" $
        decode (encode (And Anything Empty)) `shouldBe` Just (And Anything Empty)
    prop "Scope" $ \(s :: Scope) -> decode (encode s) === Just s
    prop "Expression" $ \(e :: Expression) -> decode (encode e) === Just e
    prop "Payload" $ \(p :: Payload) -> decode (encode p) === Just p
    prop "Message" $ \(m :: Message) -> decode (encode m) === Just m
```

- [ ] **Step 2: run and see the failure**

Command: `cabal test bazalt-message-test`
Expected: FAILURE on "Scope And keeps its second operand", with `key "scope2" not found`.

- [ ] **Step 3: commit** (the red test documents the bug; task 3 fixes it)

```bash
git add message/bazalt-message.cabal message/test/Main.hs message/test/Arbitrary.hs message/test/RoundTripSpec.hs
git commit -m "test(message): round-trip every message through JSON"
```

### Task 2: an unreadable journal stops the service

**Files:**
- Modify: `message/src/Message.hs` (`readMessages`)
- Modify: the callers of `readMessages` in `store/src`, `studio/back/src`, `ident/src` and `dumb/src`
- Test: `message/test/JournalSpec.hs`

**Interfaces:**
- Produces: `readMessages :: FilePath -> IO (Either JournalError [Message])` and `data JournalError = Unreadable FilePath Text | BadLine FilePath Int Text`. A missing file gives `Right []`.

- [ ] **Step 1: write the failing test**

```haskell
it "stops on the first undecodable line, naming it" $ do
    -- temporary file: one valid line, then "{not json}"
    r <- readMessages path
    r `shouldSatisfy` \case Left (BadLine _ 2 _) -> True; _ -> False
```

- [ ] **Step 2: run and see the failure** (does not compile: `readMessages` still returns `IO [Message]`)
- [ ] **Step 3: implement.** Each service prints the error on stderr and exits with a non-zero code.
- [ ] **Step 4: run the tests**: `cabal test bazalt-message-test --test-options='-m Journal'`; expected: SUCCESS. Then `cabal build all`; expected: no warnings.
- [ ] **Step 5: commit**

```bash
git add message/src/Message.hs message/test/JournalSpec.hs message/bazalt-message.cabal store/src/Main.hs studio/back/src/Main.hs ident/src/Main.hs dumb/src/Main.hs
git commit -m "fix: stop a service whose journal has an unreadable line"
```

### Task 3: single JSON options and generic instances

**Files:**
- Create: `message/src/Json.hs`
- Modify: every module of `message/src` that declares `FromJSON`/`ToJSON`, and `message/bazalt-message.cabal` (`Json` module exposed)

**Interfaces:**
- Produces: `Json.taggedOptions`, `Json.payloadOptions` and `Json.enumOptions`, all of type `Data.Aeson.Options`. Their values are today's: `TaggedObject "type" "value"`, `TaggedObject "what" "load"` and `UntaggedValue`. Task 4 passes them to the generator.
- Produces: `data Message = Message { meta :: Metadata, load :: Payload }`, encoded as `{"meta":…,"load":…}`, as today.

- [ ] **Step 1: implement.** All the instances become `genericParseJSON`/`genericToJSON` with one of the three options of `Json.hs`. The hand-written instances (`Scope`, `Type`, `Message`, the double nesting `value.value` of `Identified`) disappear, and the faulty key `"scpe1"` with them.
- [ ] **Step 2: run all the tests**: `cabal test bazalt-message-test`; expected: SUCCESS, including the red test of task 1. Then `cabal build all`; expected: no warnings.
- [ ] **Step 3: commit**

```bash
git add message/src message/bazalt-message.cabal
git commit -m "fix(message): derive every JSON codec from one set of options"
```

### Task 4: the `bazalt-gen-elm` generator

**Files:**
- Create: `gen-elm/bazalt-gen-elm.cabal`, `gen-elm/src/Ontology/Elm.hs` (orphan instances, `{-# OPTIONS_GHC -Wno-orphans #-}`), `gen-elm/app/Main.hs`
- Modify: `cabal.project` (add `gen-elm`)
- Create: `studio/front/src/Ontology/Prim.elm` (hand-written primitive codecs)
- Modify: `studio/front/elm.json` (add `"generated"` to the sources, and the dependency `NoRedInk/elm-json-decode-pipeline`)
- Create: `studio/front/generated/Ontology/**.elm` (produced by the tool, then committed)
- Create: `gen-elm/check.sh`

**Interfaces:**
- Consumes: the three options of `Json.hs` (task 3).
- Produces: one Elm module `Ontology.<Haskell module>` per `message` module. For example, `Ontology.Event.Event` exposes `Event`, `encoder` and `decoder`. Task 6 imports these names.
- Produces: in `Ontology.Prim`, `uuidEncoder`/`uuidDecoder` (which delegate to `Prng.Uuid`), `posixEncoder`/`posixDecoder` (the seconds of `aeson`, as a decimal number, converted to and from `Time.Posix`), `rationalEncoder`/`rationalDecoder` (`{"numerator","denominator"}`, with a decoder that fails explicitly outside ±2^53 instead of rounding) and `setEncoder`/`setDecoder` (a JSON list). The `HasElmType` instances of `UUID`, `POSIXTime`, `Rational` and `Set a` point to these names.
- Produces: the command `cabal run bazalt-gen-elm -- studio/front/generated`, which writes the files then runs `elm-format --yes` on them.

- [ ] **Step 1: write `gen-elm/check.sh`**: it generates into a temporary folder and compares it (`diff -r`) to `studio/front/generated`. It fails if they differ, then runs `elm make src/Main.elm --output=/dev/null` in `studio/front`.
- [ ] **Step 2: run `gen-elm/check.sh`**; expected: FAILURE, because the generator does not exist yet.
- [ ] **Step 3: implement.** For each type, derive `SOP.Generic` and `SOP.HasDatatypeInfo` with a standalone `deriving anyclass instance`. Then write the three instances `HasElmType`, `HasElmDecoder Aeson.Value` and `HasElmEncoder Aeson.Value`, with the `aeson.Options` of that type. `Main` gathers `jsonDefinitions @T` for each type, then writes `Language.Elm.Pretty.modules`.
- [ ] **Step 4: generate, then run `gen-elm/check.sh` again**; expected: `diff` is empty. `elm make` may still fail at this step, because the front does not use the generated modules yet: that is the subject of task 6. So that the step has a verifiable criterion, `check.sh` also compiles `generated/Ontology/Payload.elm` and `generated/Ontology/Message.elm` on their own, and these compilations must pass.
- [ ] **Step 5: commit**

```bash
git add cabal.project gen-elm/ studio/front/elm.json studio/front/src/Ontology/Prim.elm studio/front/generated/
git commit -m "feat: generate the Elm ontology from the Haskell message types"
```

### Task 5: round-trip test between Haskell and Elm

**Files:**
- Create: `gen-elm/app/Fixtures.hs` (executable `bazalt-fixtures`: `N` messages drawn by QuickCheck with a fixed seed, one JSON line each, plus fixed cases)
- Create: `studio/front/tests/RoundTrip.elm` (`Platform.worker`: receives a line through a port, decodes it with `Ontology.Message.decoder`, re-encodes it, and returns the result or the error)
- Create: `studio/front/tests/roundtrip.mjs`, `gen-elm/roundtrip.sh`
- Create: `message/test/CrossSpec.hs` (reads back the output of Elm and compares it to the input)

**Interfaces:**
- Consumes: the `Arbitrary` instances (task 1) and the generated modules (task 4).

- [ ] **Step 1: write the fixed cases in `Fixtures.hs`**, in addition to the randomly drawn messages: a `Scope` nested 50 levels deep of `And`, an `Expression` nested 50 levels deep, a `Metadata` with `when` = `1695927356.951`, a `MessageFlow` `Error "raison"`, and a `Payload` for each of its constructors.
- [ ] **Step 2: write `roundtrip.sh`.** It does three things: `cabal run bazalt-fixtures > in.jsonl`, then `node roundtrip.mjs < in.jsonl > out.jsonl` (the Node script compiles the worker with `elm make`), then `cabal test bazalt-message-test --test-options='-m Cross'`. `CrossSpec` checks that each line of `out.jsonl` decodes on the Haskell side and gives the same value as the matching line of `in.jsonl`, and that no line is an error.
- [ ] **Step 3: run `gen-elm/roundtrip.sh`**; expected: SUCCESS. On failure, fix the primitive codec concerned in `Ontology/Prim.elm` or the instance concerned in `Ontology/Elm.hs`, never the generated code.
- [ ] **Step 4: commit**

```bash
git add gen-elm/app/Fixtures.hs gen-elm/bazalt-gen-elm.cabal gen-elm/roundtrip.sh studio/front/tests/RoundTrip.elm studio/front/tests/roundtrip.mjs message/test/CrossSpec.hs message/bazalt-message.cabal
git commit -m "test: prove every message survives a Haskell to Elm round trip"
```

### Task 6: the Elm front switches to the generated types

**Files:**
- Modify: the Elm modules that declare `encode`/`decoder` for a `message` type (to find them: `grep -rl -E '^(encode|decoder) :' studio/front/src`). If a module contains only the type and its codecs, delete it and point its imports to `Ontology.*`. If it also contains useful functions, keep those functions and import the type from `Ontology.*`.
- Modify: the pages that read fields that have disappeared. From now on these pages follow the Haskell model, which is the reference (ADR 0010): `Event.resource` becomes `Event.flow` and `Event.qty`; `Resource` gets `qty`; `HardLink.EventResource` becomes `EventInflow`/`EventOutflow`.
- Modify: `studio/front/src/Shared.elm` (display the reason of an `Error` and a decoding failure)
- Modify: `studio/front/build.sh` (`IDBVERSION=50`, and run `gen-elm/check.sh` before compilation)
- Delete: the dead code that does not compile, `studio/front/src/Conversion.elm` and `studio/front/src/Conversion/` (ADR 0001: conversion will be taken up again at step 3 of the roadmap)

- [ ] **Step 1: write the failing e2e test** in `studio/test/playwright/tests/ontology.spec.ts`. It starts the services (`store`, `ident`, `dumb`, `studio`) on an empty journal, creates an event type then an event from the studio, and checks that `store/data/messagestore.txt` contains a line `"flow":"Processed"` for that event. A second case injects into the WebSocket a message with an unknown tag, then a message in `Error "raison"`, and checks that the studio displays both.
- [ ] **Step 2: run it**; expected: FAILURE (the event does not decode on the Haskell side, or the front does not compile).
- [ ] **Step 3: migrate the modules**, following the Elm compiler errors until `elm make src/Main.elm` passes. Then run `studio/front/review.sh`.
- [ ] **Step 4: run the e2e test and `gen-elm/roundtrip.sh` again**; expected: SUCCESS for both.
- [ ] **Step 5: commit**

```bash
git add studio/front/src studio/front/build.sh studio/test/playwright/tests/ontology.spec.ts
git commit -m "refactor(studio): use the generated ontology instead of hand-written codecs"
```

### Task 7: documentation

**Files:**
- Modify: `AGENTS.md`. The "Invariant to protect" paragraph is replaced by the following rule: the ontology is modified in `message`, `cabal run bazalt-gen-elm -- studio/front/generated` is run again, `generated/` is never touched, and `IDBVERSION` changes when the JSON changes. The "Commands" part receives `gen-elm/check.sh` and `gen-elm/roundtrip.sh`.
- Modify: `docs/adr/0010-ontology-defined-once.md` (chosen tool: `haskell-to-elm` 0.3.2.0, and why: it reproduces the `aeson.Options`, whereas `elm-street` imposes its own format)
- Modify: `docs/roadmap.md` (step 1 ticked)

- [ ] **Step 1: modify the three files, then reread `AGENTS.md` and `README.md`** to look in them for any sentence contradicted by the new code ("Documentation" rule of `AGENTS.md`).
- [ ] **Step 2: commit**

```bash
git add AGENTS.md docs/adr/0010-ontology-defined-once.md docs/roadmap.md
git commit -m "docs: explain how the Elm ontology is generated"
```
