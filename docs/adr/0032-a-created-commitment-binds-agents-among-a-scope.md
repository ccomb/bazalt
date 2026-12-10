# 0032. A created commitment binds agents among a scope

Date: 2026-12-10. Status: proposed. Amends [ADR 0023](0023-terms-create-commitments.md) and [ADR 0024](0024-tax-law-as-contract-type.md).

## Context

A workshop sells 10 oak boards for 270 € to a joinery, and 10 more to
Ines, one of its members. The tax is 20 %: each buyer pays 324 €, and the
workshop owes 54 € to the State on each sale.

The joinery is a company: the State owes it the 54 € back. Ines is a
private person: she recovers nothing.

A tax law is a contract type whose terms create commitments
([ADR 0023](0023-terms-create-commitments.md)): one where the provider of
the sale owes the State, one where the State owes its receiver. A term
fires on a type of event, whoever the parties are. So the State owed Ines
54 €, and nothing in the configuration could say otherwise.

An event type of its own for sales to persons, with the seller's side
only, gives the right tax on the sale. It fails on the credit note. A
credit note is the same exchange the other way round
([ADR 0027](0027-credit-note-as-return.md)): Ines is then the provider,
and the term "the provider owes the State" makes her owe back a tax she
never recovered.

## Decision

A term that creates a commitment says among which agents it binds the
parties it takes from what fired it: a scope, as a commitment type has for
its providers and its receivers. When the provider or the receiver taken
from the trigger is outside that scope, the term creates nothing. An agent
the term names, the State, is not concerned: it is there whoever fires the
term.

The scope says who is left out rather than who is let in: a scope "the
companies" would leave out a seller that is a cooperative, and its tax
would vanish without a word. The tax law of the workshop gives both its
terms the scope "every agent but the persons":

| what happens | the provider owes the State | the State owes the receiver |
|---|---|---|
| sale to the joinery | the workshop, 54 € | the joinery, 54 € |
| sale to Ines | the workshop, 54 € | nothing: Ines is a person |
| 2 boards credited to the joinery | the joinery, 10.80 € | the workshop, 10.80 € |
| 2 boards credited to Ines | nothing: Ines is a person | the workshop, 10.80 € |

The same two terms serve the sale and its credit note, as before. The tax
added to the price is another term and is not concerned: Ines pays 324 €.

A term that says nothing binds any agent, as all terms did.

## Consequences

- No new notion: a scope, read as everywhere else.
- An agent has one type, with no date. The type read is the one the agent
  has now, whatever the day of the sale: Ines registered as a company in
  2027 makes the State owe her the tax of her purchases of 2026. An agent
  entered again under another type is refused when that would undo a
  created commitment an event already fulfils, as for any fact that
  undoes one ([ADR 0023](0023-terms-create-commitments.md)).
- The condition is on the agent, by its type. A buyer that recovers only
  a part of the tax, or recovers it for some purchases and not for
  others, is not said this way.
- A scope by group ("the members exempt this year") waits for a scope
  that names a group, which no scope does yet.
- The JSON of a term changes: a journal written before holds terms
  without the scope, and is no longer read.

## Alternative not taken

A commitment type already says which agents may provide and receive it. A
term could create nothing when the parties fall outside the scopes of the
type it creates: a type "Tax recoverable" that persons cannot receive, and
no change to the terms nor to their JSON.

It would change what those scopes mean. Today they refuse a commitment
that someone enters; they would also make a computed one vanish, and a
journal whose tax type is already narrowed would lose tax lines with no
refusal. That choice is left open.
