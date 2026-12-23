---
name: requirements-to-configuration
description: Turn a requirements document written in business language into a Bazalt configuration, laid down through the operations of the gateway and checked on the document's own examples. Use when an organisation must be modelled for the first time, or when a new need of one must be added.
---

# From requirements to configuration

Bazalt models an organisation by configuration alone: the code never
changes. This skill takes a requirements document, written by people who
know their trade and not the engine, and turns it into that configuration.

A worked example sits beside this file: the
[requirements of a shared woodworking workshop](example/requirements.md),
and [the report](example/report.md) a language model wrote after following
the steps below on them, before the step of the tables was written: it lays
none down.

## What you need

- A gateway you can reach: its MCP tools, its HTTP routes, or
  `gateway list`, `gateway describe <operation>` and
  `gateway call <operation> '<json>'`. The description of each operation
  says when to use it and what it refuses: read it before the first call.
- The identifier of the agent you act for: the organisation the document
  speaks for. An empty journal has no agent yet: add the first agent type
  and that agent before anything else, as a caller who names no agent, then
  name it in every call after
  ([README](../../README.md), "Talk to the engine").
- A way to edit the files of this repository, for the last step. Without
  one, give in your report what you would have written.
- [`docs/business-to-rea.md`](../../docs/business-to-rea.md), which maps
  business words to notions, and [`docs/glossary.md`](../../docs/glossary.md),
  which defines the notions.

## 1. Read, and list the words

Read the whole document before any call. List, in the words of the
document:

- **who**: the organisation, its customers, suppliers, members, carriers,
  and each State that collects a tax;
- **what is counted**: each currency, each good, each service, and each
  thing told apart from the others of its kind (a lot, a serial number);
- **what is agreed**: orders, contracts, subscriptions, volumes;
- **what happens**: deliveries, receipts, payments, returns, credits;
- **the rules**: price lists, scales, payment terms, taxes, what is
  refused;
- **what they want to know**: balances, due dates, stock, margins;
- **the examples with figures**: they are the test of the configuration.

## 2. Map each word

For each word, find its row in the business glossary and write one line:
the word, the notion, the operation that lays it down.

A word with no row is not forced into the nearest notion. Write it in the
list of words not mapped, with what you would need to know, and go on with
the rest. A special case entered through `write_facts` to make an example
pass is a wrong answer: the gap is the finding.

Three traps:

- **No centre.** There is no "our company" in the engine. An event says
  who provides and who receives; "sale" and "purchase" are what each party
  sees.
- **A currency is counted like a good.** "1,000 €" is the quantity 1,000
  of the resource type euro. A rate, a catalogue price and "900 kg fill a
  pallet" are equivalences, each with the day it holds from.
- **Numbers that change have a day.** A rate voted for next year, a member
  who changes category on 1 March: ask the day, and give it.

## 3. Lay the configuration down, in this order

Each step needs the identifiers the steps before return.

1. Types of agents, then the agents, each State included.
2. Resource types: currencies, goods, services. Then each thing told apart
   from the others of its type, such as a lot.
3. Equivalences between resource types.
4. Types of groups, groups, the figures they carry, and which item is in
   which group.
5. Event types. Each says what it hands over: the rights on a thing, the
   thing itself, or the rights back for a return or a credit note.
6. Commitment types. A quantity that follows from figures is written once,
   on the type, never typed on each commitment.
7. Contract types and their terms: when a part falls due, what is added to
   a price, what a term makes someone owe. A tax invoiced on top of a
   price is one gesture, `add_tax`: what the buyer pays, what the seller
   owes the State and what the State owes the buyer, at one rate, and
   corrected together. A term said of an event type fires for the types
   under it too: keep out from under it what the term must not reach.
   When some buyers cannot recover the tax (private persons), give the
   tax `not_for_type`, the type of the agents that cannot.
8. A process type, then a process for each thing followed as a deal.

The contracts themselves come with the facts of the next step: one for
each agreement, of its contract type, before the exchanges agreed in it.

## 4. Check on the document's examples

Enter the facts of each example with figures: what is agreed, what
happens, what fulfils what. Then ask the views, and compare each figure
with the document.

- Never compute a figure yourself: a figure you computed tests nothing.
- A figure that differs has a cause in the configuration or in the
  document. Find it. Never enter a number by hand to make it match.
- An item entered wrong is taken back with `remove_item`, once nothing
  names it any more. A figure or a group link is corrected by saying it
  again, for the same day. A term of a contract type entered wrong (a
  rate, a due date) is said again with `replaces` in the operation that
  added it: `list_items` gives the terms of each contract type with their
  identifiers, and what the term created keeps its own, payments included.
  A tax entered with `add_tax` is said again with `add_tax`, and ended or
  taken back whole by any of its terms.
  A term that should not be there at all is taken back with `remove_term`. A term that was right and stops holding (a rate that
  changes on 1 January) is ended with `end_term`. An equivalence has no operation that takes it back: if one
  is wrong, say so in your report instead of writing facts by hand.

## 5. Lay down the tables they read

What they want to know (step 1) becomes tables, in their own words: a
table is configuration like the rest, and it is what the service of the tables
shows them.

- One table for each thing they want to know, with `add_table`: its name
  and the heading of each column are words of the document.
- A table is read for the agent who looks at it: "what we have to pay" and
  "what we are owed" are two tables, each keeping one way.
- A table whose lines belong to contracts says which table they open: one
  made with `contract_at_reading`, added first.
- Read each table with `read_table`, for an agent of the document, and
  compare it with an example of the document, as in step 4.
- A table computes nothing. A figure they want that no column gives is
  never put in a table made to look like it. When a view gives it (ask the
  views, as in step 4), the word is mapped and only its table is missing:
  say so in your report, with the view that gives it. When no view gives
  it, it goes with the words not mapped.

## 6. Report

- The table of words, notions and operations.
- Each example: the figure of the document, the figure of the views.
- The tables laid down, each with what the document asked that it answers,
  and the tables missing, each with the view that gives its figure.
- The words not mapped, each with its lead.
- The rows for the glossary (step 7), when you cannot edit its file.
- The questions for the authors of the document: a date not said, a
  rounding not said, two readings of one sentence.

## 7. Enrich the glossary

Add to `docs/business-to-rea.md` each new word that found its notion, and
each word that did not, in its last section. The next document starts from
there.
