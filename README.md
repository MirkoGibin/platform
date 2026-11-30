# platform

Manages the node and the k3s cluster, and gives each hosted system an isolated namespace. All it knows about a system is its name: the contract with the systems is in [docs/tenants.md](docs/tenants.md).

Rebuilding a node takes four steps: install Ubuntu Server, run the playbook, deploy the systems, restore the data. This document covers the first two.

## Status

| Item | Value |
|---|---|
| k3s version | `v1.37.1+k3s1` |
| Last playbook run | 2026-11-20 |
| Namespaces | `are-you-late`, `scp` |

## 1. Install Ubuntu Server (by hand, once per machine)

Download the latest Ubuntu Server LTS and install it from a USB stick. The only choices that matter:

| Screen | Choice |
|---|---|
| Network | Ethernet cable, not Wi-Fi |
| Disk | Entire disk (erases everything) |
| Machine name | A unique name (the first node is `jak-scp`) |
| User | The same as in `ansible/inventory.yml` (`ansible_user`) |
| SSH | **Install OpenSSH server** |
| Additional packages | None |

After the first boot:

1. On the router, reserve a **fixed IP address** for the machine.
2. Write that address in `ansible/inventory.yml`.

## 2. Prepare the workstation (once)

Any Linux machine works. It needs:

- Ansible and an SSH client, from the distribution's packages;
- `kubectl`, with the client version aligned with k3s;
- the `community.general` collection, for the `ufw` module:

```bash
ansible-galaxy collection list community.general \
  || ansible-galaxy collection install community.general
```

- an SSH key in the home directory, copied to the node:

```bash
ssh-keygen -t ed25519
ssh-copy-id jak@192.168.1.198       # user and address of the node
```

The key is protected by a passphrase, which Ansible cannot ask for. Before using Ansible, in every new terminal, load it into the agent:

```bash
eval "$(ssh-agent -s)" && ssh-add
```

## 3. Configure

- `ansible/inventory.yml`: address and user of each machine. The name written here (`scp-jak`) is only an Ansible label: the node's name in the cluster is the machine's name (`jak-scp`).
- `ansible/group_vars/all.yml`: k3s version (required), home network, kubeconfig path and the list of hosted systems.

## 4. Run the playbook

```bash
cd ansible
ansible-playbook -i inventory.yml site.yml -K
```

`-K` asks for the `sudo` password of the user on the node.

### Step by step

On a new machine, or to check that a configured one is aligned:

```bash
ansible -i inventory.yml all -m ping                          # does the connection work?
ansible-playbook -i inventory.yml site.yml --syntax-check     # is the syntax valid?
ansible-playbook -i inventory.yml site.yml -K --check --diff  # what would change, touching nothing
ansible-playbook -i inventory.yml site.yml -K                 # real run
```

In `--check` mode the steps that install k3s are skipped: this is normal.

## 5. Use the cluster from the workstation

The playbook saves the admin credentials in `~/.kube/config`, where `kubectl` finds them with no other settings.

```bash
kubectl get nodes
```

Every playbook run overwrites this file. If you use other clusters in the future, change `kubeconfig_path` in `ansible/group_vars/all.yml`.

## What the playbook does

**Role `base`** (all machines)
- base packages;
- lid switch ignored, suspend and hibernation disabled;
- automatic security updates;
- SSH with keys only (it stops if the key has not been copied, to avoid locking yourself out);
- firewall: SSH, the Kubernetes API and Ingress reachable only from the home network.

**Role `k3s`**
- installs the version pinned in `group_vars/all.yml`;
- the `k3s_server` group acts as server, the `k3s_agent` group joins the cluster;
- to upgrade k3s, change the version and run the playbook again.

## Add a node

1. Install Ubuntu Server on the new machine (section 1) and copy the SSH key.
2. Add the machine under `k3s_agent` in `ansible/inventory.yml`.
3. Run the playbook again.

## Not covered

- **Data backups:** to be added before real data is loaded. Without backups, all of this rebuilds an empty system.
