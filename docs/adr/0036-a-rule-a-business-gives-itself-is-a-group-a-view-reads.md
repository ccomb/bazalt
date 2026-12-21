# 0036. A rule a business gives itself is a group a view reads

Date: 2026-12-21. Status: accepted.

## Context

A fruit importer buys mango purée only from suppliers it approved for it:
it visited the orchard, read the analyses, and signed. Ratna Orchards is
approved for mango purée since 1 March, Kesar Farms for guava purée until
the end of May. On 2 March Ratna delivers 1,000 kg of guava purée. Nobody
wants that delivery refused: the goods are in the warehouse and the
invoice will come. The buyer wants a list that says "this purchase is
covered by no approval", to act on.

The book calls this a Policy (page 112): a rule that applies to groups of
events, resources or agents, and whose enforcement goes from notifying to
refusing. The glossary recorded that a rule a client configures was
absent, and two leads of `business-to-rea.md` waited for it.

## Decision

Such a rule needs no new kind of fact. An approval is a **group**, of a
group type of its own, that holds the supplier and the article, each from
a day (`put_in_group` with `since`, `take_out_of_group`, ADR 0029). A group
may hold items of several kinds: `add_group` without `holds` makes one.

One view reads them: `unlisted` lists, for an agent, each event that
handed it rights over something when no group of the given type names its
provider and its resource type together on the day of the event
(`Rea.Hierarchy.namedTogether`).

- An item is named by itself, or by its type or a type above: an approval
  for an article holds for its lots, one for an agent type for its agents,
  one for a single lot for that lot alone.
- A group always names both sides. A supplier approved for whatever it
  sells is in a group with the resource type above all of it, and the
  stock a journal opens with is covered the same way. A group that names
  one side only covers nothing: an approval a supplier was taken out of is
  not an approval for everyone.
- An article that no group names, itself or by a type above, is listed
  with every purchase of it: the rule asks what no approval allows, so a
  new article does not escape it.
- The group type of the approvals lets an item be in several groups: an
  article has as many approvals as suppliers.

**The view notifies and refuses nothing.** `rules` does not read these
groups: a fact is refused when it breaks the ontology, the same for every
client (ADR 0018), never because a client's rule dislikes it.

## Consequences

- The rule is configuration: a group type, groups, links. It is shown,
  dated and corrected like any other group.
- A rule that must refuse (a member without the certificate may not use
  the machine) is not covered: that is a decision of its own, since it
  would let configuration stop a fact from entering the journal.
- A rule about something else than who provides what (a quantity above a
  threshold, a price below a floor) is not a group of two items: the alert
  on a volume consumed is read today from the follow-up of a contract.
- `rules` does not check what is put in a group: an item that is neither
  an agent nor a resource names no side, and a group left with one side
  covers nothing.
