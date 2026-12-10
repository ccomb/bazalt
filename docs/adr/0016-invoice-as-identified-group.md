# 0016. An invoice is an identified group, not a notion of the ontology

Date: 2026-11-06. Status: accepted, amended by
[ADR 0024](0024-tax-law-as-contract-type.md): the payment and tax
commitments an invoice brings together are created by terms, not entered;
and by [ADR 0027](0027-credit-note-as-return.md): a credit note is an
exchange the other way round, not a payment commitment made smaller.

## Context

Hruby's book makes the invoice a *Materialized Claim*: the imbalance of an
exchange made visible. The notion stays blurry, because an invoice plays
three roles at once: it describes a transaction, it requests a payment and
it serves as a legal record.

Accounting adds a fourth view. A sales invoice of 6,720 € excluding VAT is
recorded there in three entries: 8,064 € debited to the customer (411),
6,720 € credited to sales (707), 1,344 € credited to VAT collected
(44571). None of these entries is a fact. The customer balance is computed
(delivered minus paid), the sale is the euro value of a delivery, and VAT
is a commitment towards a third agent, the State. These entries also
depend on who keeps the books: at the customer's, the same invoice becomes
a purchase (607), a supplier debt (401) and deductible VAT (44566). This
is McCarthy's thesis (1982): receivables, debts and sales are derived from
events.

## Decision

There is no "invoice" notion and no *Materialized Claim* in the ontology.
An invoice is a group (*Group*) of a configured type "Invoice", which
brings together:

- the events it covers (the delivery of 6 October);
- the payment commitment it sets (8,064 € before 6 November) and the VAT
  commitment towards the State;
- an identifier from a gapless sequence assigned by `ident`
  (`F-2026-0123`).

A payment is matched against the payment commitment, not the document. The
balance a customer owes is computed: what was delivered to them, minus
what they paid.

Other documents are configured the same way. A credit note reduces a
payment commitment. A pro forma covers commitments instead of events. A
purchase order brings commitments together.

## Consequences

No invoice-specific code: group types, identifiers and commitments are
enough, which respects ADR 0002. Accounting entries remain a computed
view, exported by a connector (ADR 0004).

The schedule can be asked for one group: it then gives what the invoice
asks for, tax included, what is left to pay on it, and the credit note put
in the same group beside it. It adds the rows up between each two
agents: an invoice of 410.40 € with a credit note of 43.20 € in its group
gives both totals, and 367.20 € as what is left to pay, then nothing
once 367.20 € are paid.

One capability is missing: an issued invoice can no longer be changed; it
is corrected by a credit note. It will have to be possible to freeze a
group, that is, to refuse any link added or removed after it is issued.
The append-only journal lends itself to this.
