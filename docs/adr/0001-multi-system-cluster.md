# ADR-0001: One cluster for several systems

- **Status**: Accepted; where the list of systems lives is changed by [ADR-0005](0005-configuration-outside-the-repository.md)
- **Date**: 2026-11-02

## Context

There is one home server running k3s. It must host several independent systems, which do not interact and share only the machine. The node used to be configured by a playbook inside the repository of one of those systems, which therefore ended up owning shared infrastructure.

## Options considered

1. **A `platform` repository creates namespaces from a list of names.** This is the usual platform team model: isolation is guaranteed for everyone and no system can forget it. The platform knows the systems' names.
2. **Each system creates its own namespace.** The platform does not know the systems exist, but isolation depends on each of them.
3. **Monorepo.** One context, but the systems share no code and have different visibility: one is public, the others are not.

## Decision

Option 1. `platform` owns the node, k3s and the namespaces, and knows only the systems' names. Each system owns everything inside its namespace. The boundary is written in `docs/tenants.md`.

A decision or spec in one repository drives that repository only.

## Consequences

- **What becomes easier**: adding a system, which is one name in a list; releasing a system without being able to touch the others, once ADR-0002 enforces permissions.
- **What becomes harder or costs more**: a new namespace needs a change in `platform`; work across repositories must be split into several issues.
- **What would reopen the decision**: systems starting to share real code; frequent PRs to coordinate across repositories; several nodes with different needs.
