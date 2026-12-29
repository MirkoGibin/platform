---
status: accepted
date: 2026-12-29
issue: "#13"
---

# 0005. Keep each installation's configuration outside the repository

Changes one part of [ADR-0001](0001-multi-system-cluster.md): where the list of hosted systems lives. The rest of that record stands.

## Context

The repository is public and is meant to be rebuilt from scratch by anyone, its owner included. It held the values of one home: addresses, machine name, login user and the list of hosted systems. A reader had no use for them, and using the repository elsewhere meant editing tracked files. The defaults sat next to the playbook, where in Ansible they take precedence over an inventory, so a user's own values would have been ignored.

## Considered options

1. Tracked files with real values, which each user edits in their own copy.
2. A tracked example with fictional values; the real configuration is a copy of it in a folder outside the repository.
3. A second, private repository for the configuration.
4. The configuration in this repository, encrypted with Ansible Vault.

## Decision outcome

Chosen option: "example in the repository, configuration outside it", because the public files then describe any installation, updating the repository never touches the user's values, and an accidental commit cannot publish them.

- The list of hosted systems is part of the configuration. Adding a system is a change to the installation, not to this repository.
- Defaults that a user may change live in the `defaults/` of the role that uses them.
- The playbook stops before touching a node when a required value is missing, or when the home network is still the one of the example.
- The configuration holds no secrets. SSH keys, passwords, the kubeconfig and the join token stay on the machines.

A private repository is not needed for a few lines edited rarely. The folder can become one later with no change here. Vault is meant for secrets, and would add a password to every run.

## Consequences

- Good: the repository can be cloned and used without editing it, and shows nothing about a specific home.
- Good: every value has one documented place.
- Bad: the configuration has no history and no backup of its own. Its owner must keep a copy.
- Bad: a change that needs a new value requires each user to add it to their configuration by hand.
- Reopen when: Argo CD ([ADR-0002](0002-gitops-direction.md)) needs to read an installation's configuration from git.
