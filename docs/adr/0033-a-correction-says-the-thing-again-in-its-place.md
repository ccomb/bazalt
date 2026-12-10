# 0033. A correction says the thing again in its place

Date: 2026-12-10. Status: proposed. Amends [ADR 0023](0023-terms-create-commitments.md) and [ADR 0024](0024-tax-law-as-contract-type.md).

## Context

A workshop enters its tax law at 10 % where it should be 20 %. It sells
10 oak boards for 270 €, owes the State 27 €, sees the mistake, and has
already paid.

Taking the term back and entering it again gives the term a new
identifier, and the commitment it creates takes its own from the term
([ADR 0023](0023-terms-create-commitments.md)): the payment is then
attached to a commitment that no longer exists. It has to be unassigned,
the term taken back, entered again, and the payment assigned again. Four
gestures for one wrong figure, and the rules refuse the second while the
first is not done.

The same tax is three terms: what the buyer pays on top of the price,
what the seller owes the State, what the State owes the buyer who
recovers it ([ADR 0024](0024-tax-law-as-contract-type.md)). Nothing links
them. A rate corrected on one and forgotten on another leaves a buyer who
pays 324 € and a seller who owes 27 €, and nothing says so.

An association rounds its fees to the euro from 2028. The rule is on the
commitment type, and no operation changed a commitment type: the rounding
had to be foreseen the day the type was created.

## Decision

What is entered wrong is said again whole, under the identifier it
already has. The fact is the one that added it: a contract type with its
terms, a commitment type. Nothing new enters the ontology.

- **A term** is said again by the operation that added it, which takes
  the identifier of the term. The term keeps its identifier and its place,
  so the commitments it creates keep theirs, and a payment stays assigned.
  The rules refuse it only when an event fulfils a commitment that would
  no longer be created, or would become another debt
  ([ADR 0023](0023-terms-create-commitments.md)).
- **A commitment type** is said again the same way. A promise carries
  the quantity rule it was written with: those already in the journal
  keep theirs, those written afterwards follow the corrected rule. Who
  may give, who may receive and what may be exchanged are kept when they
  are not said again, so that a correction never opens a type to every
  agent or every resource.
- **A tax invoiced on a price** is entered in one gesture, which writes
  its three terms at one rate. The identifiers of the second and the third
  are made from the first, so the first names the tax. Said again, the
  three are corrected together. Ended or taken back by any of the three,
  the tax ends or leaves whole. One of the three is never said again
  alone.

| the workshop's tax | before | now |
|---|---|---|
| 10 % corrected to 20 %, tax not paid | take back three terms, enter three | say the tax again |
| 10 % corrected to 20 %, tax paid | unassign, take back, enter, assign again | say the tax again: the payment stays |
| 21 % from 1 July | end three terms, enter three | end the tax, enter the new one |

## Consequences

- A correction is still a fact of the journal, dated and attributed: the
  journal shows the type before and after.
- Whoever says a thing again says all of it: what is left out is
  forgotten, the days a term holds included. The list of items shows a
  contract type's terms and a commitment type's rule as the journal
  stores them, to be read first.
- A tax holds together by the identifiers of its terms, not by a notion
  of the ontology. A fact written by hand can still set its three terms
  apart, and a tax entered term by term stays three separate terms.
- A tax entered in one gesture has one rounding step, for the price and
  for the currency of the State, and always has the side where the State
  owes the buyer. A tax made another way is entered term by term.
- A type cannot be opened again to every agent by saying it again, and
  the operation has no word for what may be exchanged: that limit, set in
  the studio, stays as it is.
- Only the quantity of a promise already written is out of reach. Its
  type moved under another parent, or under none, changes which terms
  fire on it, for the past as for the future: the terms are read again at
  every replay.

## Alternative not taken

A tax as one effect of a term in the ontology: one term that adds to the
price and creates both commitments. The three could then never drift
apart. It changes the JSON of every journal and the generated ontology of
the studio, for what the identifiers already give to every interface that
goes through the operations.
