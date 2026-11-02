# ADR-0002: Direction: GitOps with Argo CD

- **Status**: Accepted
- **Date**: 2026-11-02

## Context

The cluster API is reachable from the home network only, so an external service such as GitHub Actions cannot deploy directly. Work sessions are infrequent: it must be quick to see what should be running and whether it is. The project is also meant as training on standard professional practice.

## Options considered

1. **Argo CD.** The cluster reads from git. Its interface shows differences at once and, with AppProjects, it limits each system to its own namespace. It is the heavier of the two.
2. **Flux.** Same model, lighter, with no bundled interface.
3. **Deploy only with Ansible and `kubectl` from the workstation.** No extra component, but no drift detection, and deploys depend on the workstation.
4. **GitHub Actions with a runner inside the home network.** Rejected: on a public repository, a third-party PR could run code inside the home network.

## Decision

Option 1, as a direction. Ansible stays for the node, k3s and namespaces. Argo CD gets its own spec and is installed after the first system is running, with the smallest system as its first tenant.

## Consequences

- **What becomes easier**: rollback with `git revert`; no cluster credentials on GitHub; the boundary in `docs/tenants.md` becomes an enforced permission.
- **What becomes harder or costs more**: one more component to keep updated, estimated at around 1 GiB of memory, to be measured at installation; systems need manifests in git and, for code, images in a registry.
- **What stays out**: secrets do not go through git and Argo CD does not manage them. This is a simplification compared with SOPS or a secret manager, to be reconsidered as secrets grow.
- **What would reopen the decision**: not enough memory on the node; maintenance out of proportion to the number of services.
