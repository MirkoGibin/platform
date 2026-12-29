# platform: design

How the node and the cluster are set up today. Why they are set up this way is in the decision records in [`adr/`](adr/); how they came to be is in the issues and in git. How to install a node and run the playbook is in the [README](../README.md).

## 1. Goal

`platform` describes the node and the k3s cluster and brings them to the described state. It gives each hosted system, or tenant, an isolated namespace. All it knows about a system is its name: decisions, manifests, secrets and data of a system live in that system's repository ([ADR-0001](adr/0001-multi-system-cluster.md)). The names, like every value of a real installation, come from a configuration kept outside this repository ([ADR-0005](adr/0005-configuration-outside-the-repository.md)). What a system can expect from the cluster, and what it must do in return, is in [`tenants.md`](tenants.md).

## 2. Overview

```
workstation (any Linux machine)                home network only
  ansible-playbook site.yml  ── SSH ──►  node (Ubuntu Server, k3s server)
  kubectl                    ── 6443 ─►    ├── kube-system: Traefik, CoreDNS, local-path, metrics-server
                                           ├── <system-a>     (namespace + isolate-namespace)
                                           └── <system-b>     (namespace + isolate-namespace)
```

There is one node, which is both the k3s server and the only place where workloads run. The playbook runs from the workstation and reaches the node over SSH. `kubectl` uses the admin kubeconfig that the playbook saves on the workstation.

## 3. The playbook

`ansible/site.yml` runs five plays, in this order:

| Play | Hosts | Role |
|---|---|---|
| Check the configuration | all | none: it stops when a required value is missing or a value is not valid, before connecting to a node |
| Base machine configuration | all | `base` |
| Server node - k3s | `k3s_server` | `k3s`, as server |
| Agent nodes - k3s | `k3s_agent` (none today) | `k3s`, as agent |
| Namespaces of the hosted systems | `k3s_server` | `namespaces` |

The values come from four places:

| Where | What |
|---|---|
| Configuration of the installation, a folder outside the repository copied from `ansible/inventory.example/` | machines, login user, home network range (`lan_cidr`), hosted systems (`systems`); it can also override the defaults |
| `ansible/roles/k3s/defaults/` | k3s version, where the kubeconfig is saved |
| `ansible/roles/base/defaults/` | whether the machine is a laptop (`base_laptop`), off by default |
| `ansible/roles/base/vars/` | the internal networks of k3s: constants, not settings |

None of them holds a secret. SSH keys, the `sudo` password, the kubeconfig and the k3s join token stay on the machines, and each system creates its own Kubernetes Secrets. The collections the playbook needs are in `ansible/requirements.yml`. Every run brings the node back to the described state and changes nothing when it is already there. Tasks that need k3s installed are skipped under `--check`, so a dry run works on any node.

## 4. The node (role `base`)

- Base packages: `curl`, `ufw`, `unattended-upgrades`.
- On a machine with `base_laptop: true`, a laptop used as a server, the lid switch is ignored, and suspend and hibernation are masked. Turning the setting off later does not undo this.
- Security updates are installed automatically.
- SSH accepts keys only, and no root login (`/etc/ssh/sshd_config.d/10-platform.conf`). The role stops before disabling passwords if the user has no authorized key, to avoid a lockout.
- Firewall (`ufw`), default deny on incoming traffic:

| Allowed | From |
|---|---|
| SSH (22), Kubernetes API (6443), HTTP and HTTPS (80, 443) | home network |
| kubelet (10250/tcp) and flannel VXLAN (8472/udp), for other nodes | home network |
| everything | the pod and service networks of k3s (`10.42.0.0/16`, `10.43.0.0/16`) |

## 5. The cluster (role `k3s`)

- k3s is installed at the version pinned in `k3s_version`, with the official install script of that same version, taken from the k3s repository and checked against the sha256 in `k3s_install_script_sha256`. A run installs or upgrades k3s only when the installed version differs, so upgrading means changing the version, adding the sha256 of its script and running the playbook. A version without a sha256 stops the run before k3s is touched.
- The server's certificate also covers the node's address, and the server's kubeconfig is readable by root only.
- The playbook copies the admin kubeconfig to the workstation (`k3s_kubeconfig_path`, mode 0600), pointing at the node's address instead of `127.0.0.1`.
- Agent nodes join with the server's token, read from the server at run time and never written to the workstation. The install task does not log it.
- k3s brings Traefik as Ingress controller, `local-path` as default storage class (volumes are directories on the node's disk, deleted with their claim), CoreDNS and metrics-server. They run with their k3s defaults.

## 6. Tenants (role `namespaces`)

The `systems` list in the configuration holds the tenants' names. For each name, the role applies on the server node, with `k3s kubectl apply` and the manifest on stdin:

- the Namespace with that name;
- the NetworkPolicy `isolate-namespace`: all pods of the namespace accept ingress only from the same namespace and from `kube-system`. Egress is not limited ([ADR-0003](adr/0003-namespace-isolation-on-ingress-only.md)).

The role reports a change only when `kubectl` changes an object. It never deletes: a name removed from the list leaves its namespace and data in place ([ADR-0004](adr/0004-the-playbook-never-deletes-a-namespace.md)).

Running the manifest through `kubectl` on the node needs no Kubernetes libraries on either machine and uses the node's own admin credentials.

The rules for tenants are a convention while there is one admin kubeconfig. The direction to enforce them is Argo CD, with one project per system ([ADR-0002](adr/0002-gitops-direction.md)), which is not installed yet.

## 7. Changes

A change reaches the node in two steps: it merges to `main` through a pull request, then the owner runs the playbook from the workstation, because the cluster API and SSH are reachable from the home network only. Work still to do lives in this repository's issues.

## 8. Verification

| What | How |
|---|---|
| Syntax and style | the `lint` check on every pull request: `ansible-lint`, which includes the playbook syntax check, and `shellcheck` |
| What a run would change | `ansible-playbook -i <configuration folder> site.yml -K --check --diff`, by the owner |
| Idempotence | a second real run reports `changed=0` |
| Isolation and egress | `tests/check-tenancy.sh <namespace-a> <namespace-b>`: a pod in A reaches a server in A, a pod in B does not, and a pod in A completes an HTTPS request to the internet. Its pods are removed on exit |

## 9. Known limits

- **One node:** if the machine stops, every system stops.
- **No backups:** volumes live only on the node's disk. Backups must exist before a system keeps data that matters.
- **No ResourceQuota:** a system that ignores the per-pod limits asked in `tenants.md` can slow down the others.
- **One admin kubeconfig:** the tenant rules are not enforced (section 6).
- **Open egress:** a pod can reach the home network ([ADR-0003](adr/0003-namespace-isolation-on-ingress-only.md)).
