---
status: accepted
date: 2026-11-02
issue: "#3"
---

# 0004. The playbook never deletes a namespace

Recorded on 2026-11-30 from the original design spec.

## Context

The namespaces are created from the `systems` list in `ansible/group_vars/all.yml`. Deleting a namespace deletes every object in it, including the volumes of the `local-path` storage, whose data is then removed from the node's disk. There are no backups. A list can lose a name by mistake: a typo, a bad merge, an edit meant for something else.

## Considered options

1. Reconcile: the playbook deletes every platform-managed namespace that is no longer in the list.
2. Create only: the playbook creates and updates the namespaces in the list and never deletes one. Deleting is a manual operation.

## Decision outcome

Chosen option: "create only", because a mistaken edit of a list must not be able to destroy a system's data.

## Consequences

- Good: removing a name, by mistake or on purpose, never loses data.
- Bad: the cluster can hold namespaces that are no longer in the list, and nothing reports them.
- Bad: retiring a system takes two steps: remove its name, then delete its namespace by hand, once its data is no longer needed.
- Reopen when: backups of the systems' data exist, or Argo CD takes over the lifecycle of the namespaces ([ADR-0002](0002-gitops-direction.md)).
