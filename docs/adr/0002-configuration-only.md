# 0002. No client vocabulary in the code

Date: 2026-11-03. Status: accepted.

## Context

This is the founding idea of Modelyz. Several notions of a members'
association (member, member number, index, rate) have already been
modelled as pure configuration in the studio, without a single line of
specific code. With AI agents, the idea becomes concrete: an agent can
turn an ERP requirements document into configuration, and the resulting
system is usable right away.

## Decision

The code contains only REA notions. Every concept and every word specific
to a client ("member", "mango purée", "FOB incoterm") lives in the
configuration: types, identifiers, values, groups, rules.

A client extends its tool at two levels only: by adding configuration to
the engine, or by building an interface that goes through the API. No
extension writes directly to the storage.

## Consequences

If a client need cannot be expressed as configuration, it is a gap in the
REA engine. It is filled by a general REA notion, never by a special case.
