# 0035. What is proposed waits in the journal for a yes

Date: 2026-12-21. Status: proposed. Completes
[ADR 0020](0020-ai-agents-write-facts.md), which announced it.

## Context

A fruit importer receives the invoice of its carrier: one sea freight,
2,000 €. An assistant reads the document and enters the order, the money
owed and the freight carried. If it read 2,000 where the invoice says 200,
the schedule shows 2,000 € to pay, the margin of two deals is wrong, and
nothing tells the accountant that no person ever looked at these lines.

The same importer prepares a contract for an ice-cream maker: 5,000 kg of
purée to deliver in June. The contract is not signed. It must be in the
journal, said to be only proposed, and its 5,000 kg must not be counted
as sold.

Today every fact that enters the journal counts at once. What is not sure
yet is either kept out of the journal, where nobody sees it, or entered
and taken for true.

The first weeks, the importer checks every line the assistant enters.
Once the assistant is trusted, its lines are to count at once, and still
be told apart from those a person approved.

## Decision

An event, a commitment or a contract can have a **status**:

| status | said by | counted |
|---|---|---|
| proposed | the message that writes the item | no |
| validated | a person, afterwards | yes |
| cancelled | a person, afterwards | no |
| auto | the message that writes the item | yes |

No message can say an item is born validated or cancelled, and no fact
can say an item is proposed or auto: the message that writes the item does.

An item that has none counts, as every item did before.

- **The status an item is born with is in its message**, beside its
  author ([ADR 0020](0020-ai-agents-write-facts.md)). The interface says
  it: the proxy in front of the gateway says that what the assistant
  enters is proposed, or auto, as it says who the assistant is. There is
  no moment where the freight is in the journal and not yet proposed.
- **A later status is a fact** that names the item: validated or
  cancelled. It is dated and carries its author, when its interface
  names one. The latest holds.
- **What is proposed or cancelled stays in the journal.** Other facts can
  name it: the commitment of the proposed contract names that contract.
  The views read the journal without it, as if it had been taken back:
  the schedule does not show the 2,000 €, and the 5,000 kg are not
  reserved. A commitment counts only if what it names does: its contract, the
  commitment it is exchanged for, the volume it is made within.
- **A fact is checked against what counts and what it names itself.**
  The assistant proposes the payment of a debt. The accountant enters
  the same payment by hand: it is accepted, since what is only proposed,
  or cancelled, does not close a debt. The operations decide on the same
  state: "all that is left to pay" ignores a proposed payment, and a cost
  is split by what counts.
- **What is entered as proposed is checked with everything that waits
  for a yes.** The assistant proposes a delivery, then its payment: the
  payment covers the tax the delivery adds to the price, though neither
  counts yet. Reading the same bank line twice, it is told at the second
  proposal that the debt is already paid by what waits.
- **A status that makes an item count is checked as the entry of that
  item**, with what it fulfils and what fulfils it. The proposed
  payment above can no longer be validated once the accountant entered
  it by hand: it would pay the debt twice.
  **A status that stops an item counting is checked as taking it back**:
  cancelling a sale is refused once the tax it created is paid, as taking
  the sale back would be ([ADR 0023](0023-terms-create-commitments.md)).
- **One yes carries what the item needs to count** and is still proposed.
  The freight above is three items, the two commitments of its exchange
  and the event: validating the event validates the three, and their
  contract if it is proposed too. A yes to a volume does not carry the
  calls made within it. A contract is cancelled with its commitments.
- **An answer holds for what the person saw.** The assistant, trusted to
  enter as auto, records a payment of 200 €, and the accountant says yes. It
  then writes that payment again as 2,000 €: the payment counts for 2,000 €,
  and is auto again, to be checked. So is an item the accountant entered
  and the assistant writes again. Writing an item again never changes whether
  it counts: what was refused stays refused when it is written again as auto,
  waits again when it is written again as proposed, and what waits still
  waits. An item written again without a change keeps its answer.
- **A table says whether it shows what waits for a yes.** The importer
  has a signed order of 3,000 kg and the contract of the ice-cream maker,
  5,000 kg, still proposed. The table of every day shows the order alone.
  A table of follow-ups made to show what is proposed shows both rows,
  the second said proposed, and its total is 3,000 kg. A row that waits
  is computed as if it counted, alone: a delivery that is only proposed
  shows as delivered on no row. Such a table must show the status of its
  rows, which is the only thing that tells the two apart. What is
  cancelled is in no table.
- **Who only proposes changes nothing that counts.** A message entered as
  proposed is refused unless it enters an item, or names, figures, groups
  or fulfils with one that does not count. It cannot take back, correct
  what counts, change a rate or a type. No message that carries a status
  can say the status of an item: a person validates.

Here "cancelled" is the answer no to what was proposed. The earlier
decisions that speak of cancelling a fact mean taking it back: what is
taken back leaves the state of the journal, what is cancelled stays in
it, with who said no and when. And "validated" here is the yes of a
person, not the two stages in which every fact is checked
([ADR 0018](0018-rules-as-processor.md)).

## Consequences

- One field in the metadata of a message and one kind of fact in
  `message`. Nothing changes in the seven entities.
- The views and the rules keep their code: they are given the journal
  without what does not count.
- What waits for a yes is listed: the items that have a status, with
  that status and whether they count.

## Not decided here

- **A yes that is not a signature.** One status says both "a person
  checked this line" and "the customer signed". A draft that a
  salesperson has reviewed and the customer has not signed stays
  proposed, and nothing says it was reviewed.
- **Who may validate.** The rights of each user are configuration
  ([ADR 0012](0012-users-as-agents.md)) and are not written yet. Until
  then the proxy holds them: it gives the status header to the
  assistant and not to the accountant.

## Limits

- **Only a table of follow-ups shows what waits.** The schedule, the
  stock and the other views have no such choice yet, and no table shows
  a proposed event. A call that waits within a volume that counts has no
  row either: a call is counted in the row of its volume, which reads
  what counts.
- **A status has no day.** A table read as of last month counts what is
  validated today and no longer counts what was cancelled today.
- **A resource, an agent, a process or a group has no status.** A new
  lot, a new customer or the document the assistant read, a group that
  holds its lines, counts at once. It moves nothing by itself, and only a
  person sorts it into another group.
- **An item taken back can be entered again as proposed.** What is
  entered as proposed is new when the journal no longer holds its
  identifier. An agent, a resource or a group that was removed and is
  written again under its old identifier, which no operation does but
  `write_facts`, is read again by what still names it.
- **What was entered before this decision, or without the proxy, has no
  status and counts**, whoever wrote it: the command line of the gateway
  and the studio say none.
- **The same status holds for every party.** The invoice the carrier
  sent, not yet checked by the importer, does not count for the carrier
  either.
- **What an assistant changes around an item is not listed.** One that
  enters as auto can also give an item a figure, put it in a group, say what
  it fulfils or take it back: this counts at once, and the item is not listed
  to be checked for it.
- **A cost already split is not split again** when an event that moved a
  lot is validated or cancelled afterwards.
- **The studio counts everything**: it does not read the statuses.
