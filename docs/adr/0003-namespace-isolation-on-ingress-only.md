---
status: accepted
date: 2026-11-02
issue: "#3"
---

# 0003. Isolate each namespace on ingress only

Recorded on 2026-11-30 from the original design spec.

## Context

The cluster hosts independent systems that do not talk to each other ([ADR-0001](0001-multi-system-cluster.md)). A fault or a compromise in one system should not let it reach the pods of another. The Ingress controller, Traefik, runs in `kube-system` and must reach every system's pods. Systems need the internet: at least one of them reads an external service. The platform knows only the systems' names, not whom they talk to. k3s enforces NetworkPolicies with its embedded controller, with no extra component.

## Considered options

1. No NetworkPolicy: every pod reaches every other pod.
2. One policy per namespace, on ingress only: pods accept traffic from their own namespace and from `kube-system`; egress is not limited.
3. Default deny on ingress and egress, with each system's allowed destinations listed in the platform.

## Decision outcome

Chosen option: "ingress only", because it keeps systems apart with one generic policy that the platform owns, and needs no knowledge of what each system does. Limiting egress would require the platform to know each system's destinations, which belong in that system's repository.

The policy is the NetworkPolicy `isolate-namespace`, created with each namespace.

## Consequences

- Good: a system cannot open connections to another system's pods; adding a system needs no per-system rule.
- Good: a system can add its own policies in its namespace. Policies only add allowed traffic, so a system can open its own pods further, but never another system's.
- Bad: egress is open, including towards the home network. A compromised pod can reach other devices at home.
- Bad: every pod in `kube-system` can reach every system's pods.
- Bad: for its first seconds, a new pod's connections to pods in an isolated namespace may be refused, until the controller has seen the pod. Systems must retry at startup.
- Reopen when: two systems need to talk to each other, or egress towards the home network must be limited.
