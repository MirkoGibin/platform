# Shared platform for several systems: design

- **Status**: approved
- **Date**: 2026-11-02
- **Related decisions**: [ADR-0001](../../adr/0001-multi-system-cluster.md), [ADR-0002](../../adr/0002-gitops-direction.md)

This spec drives the `platform` repository only. How a system uses the cluster is decided in that system's repository.

## 1. Goal

`platform` describes the node and the k3s cluster and brings them to the desired state. It gives each hosted system an isolated namespace. All it knows about a system is its name.

### Success criteria

1. The playbook runs from this repository and, on the existing node, produces no changes caused by the move.
2. Each listed system has its own namespace, with ingress isolated from the other namespaces.
3. A pod in a tenant namespace can reach the internet.
4. `docs/tenants.md` is enough for a system to know what it can expect from the cluster.
5. The repository holds no secrets, and no decisions, paths, manifests or data of the hosted systems.

### Out of scope

- Argo CD: the direction is set by ADR-0002, and its installation gets its own spec.
- ResourceQuota, backups, registry, CI.
- Reinstalling the node: it stays as it is and keeps its name, `jak-scp`.

## 2. Repository contents

```
platform/
├── README.md            node guide and "Status" table
├── CLAUDE.md            repository rules and known problems
├── .gitignore
├── ansible/
│   ├── inventory.yml
│   ├── site.yml
│   ├── group_vars/all.yml
│   └── roles/{base,k3s,namespaces}/
└── docs/
    ├── tenants.md       contract with the hosted systems
    ├── adr/
    └── superpowers/
```

Documents, comments, Ansible task names and commit messages are in English. Documents do not mention the operating system of the workstation: the workstation is any Linux machine.

The `base` and `k3s` roles, the inventory and `group_vars` come from the `infra/` folder of SCP. Their behaviour does not change: only comments and task names are translated, and references to the workstation's operating system are removed. The host name `scp-jak` in the inventory and the file `10-scp.conf` on the node stay: renaming them would cause changes with no benefit. They are historical labels.

The parts of `infra/README.md` and `SCP/CLAUDE.md` about the node, k3s and known problems become this repository's `README.md` and `CLAUDE.md`, in English.

## 3. The `namespaces` role

In `group_vars/all.yml`:

```yaml
systems:
  - are-you-late
  - scp
```

For each system, the role applies on the server node, via `k3s kubectl apply -f -` with the manifest on stdin:

- the **Namespace** with that name;
- the **NetworkPolicy** `isolate-namespace`, which selects all pods and allows ingress only from the namespace itself and from `kube-system`.

`kube-system` stays allowed because it hosts Traefik, the Ingress offered to the systems. The policy does not limit egress.

The role is idempotent: it reports a change only if the `kubectl` output is not `unchanged`. It is skipped under `--check`, like the other tasks that need k3s installed.

The role never deletes. Removing a name from the list does not remove the namespace: that is a manual, deliberate operation, because it would also delete the system's data.

## 4. Contract with the systems (`docs/tenants.md`)

**The platform offers:**

- one namespace per system, with its ingress isolation;
- k3s at the version set in `group_vars/all.yml`;
- Traefik as Ingress, reachable from the home network only;
- `local-path` storage, which keeps data on the node's disk, without backups;
- egress to the internet;
- access to the Kubernetes API from the home network.

**The platform asks each system to:**

- create objects only in its own namespace, with no cluster-scoped objects;
- not create the namespace: to get a new one, open an issue in `platform`, which adds the name to the list;
- declare CPU and memory limits for every pod;
- bring its own secrets and its own deploy, which the platform does not know about.

**Known limit:** while there is one admin kubeconfig, these requests are a convention, not an enforced permission. ADR-0002 resolves this.

## 5. Status

The README has a "Status" table, updated by hand in the same commit as the work it refers to: k3s version, date of the last playbook run, namespaces present. It does not describe what runs inside the namespaces.

Work still to do lives in this repository's issues, which appear on the shared board.

## 6. Verification

| What | How |
|---|---|
| Syntax | `ansible-playbook --syntax-check` |
| The move is harmless | `--check --diff` on the real node, run by the user because it needs the SSH key and the `sudo` password. Every reported change must be explained. If it comes from the move, stop and fix it |
| Idempotence | a second run of the `namespaces` role reports no changes |
| Isolation | with test pods, a pod in `scp` cannot reach a pod in `are-you-late`, while a pod in the same namespace can. The pods are removed afterwards |
| Egress | a test pod in a tenant namespace completes an HTTPS request to any site. Egress has never been tried on this cluster |
| Cleanliness | search the repository and its history for tenant data, secrets and workstation details before the first push |

## 7. Risks

- **Single node:** if the machine stops, all systems stop. Accepted.
- **Shared resources:** without ResourceQuota, a runaway service can slow down the others. Per-pod limits reduce the risk; quotas will be considered when the systems have real services.
- **Node firewall:** ufw might block pod traffic. The egress check tests this before any system depends on it.
