# platform

Manages the node and the k3s cluster, and gives each hosted system an isolated namespace. All it knows about a system is its name, from a configuration that each installation keeps outside this repository. The contract with the systems is in [docs/tenants.md](docs/tenants.md).

Rebuilding a node takes four steps: install Ubuntu Server, run the playbook, deploy the systems, restore the data. This document covers the first two.

## 1. Install Ubuntu Server (by hand, once per machine)

Download the latest Ubuntu Server LTS and install it from a USB stick. The only choices that matter:

| Screen | Choice |
|---|---|
| Network | Ethernet cable, not Wi-Fi |
| Disk | Entire disk (erases everything) |
| Machine name | A unique name |
| User | Any; you will write it in the configuration (`ansible_user`) |
| SSH | **Install OpenSSH server** |
| Additional packages | None |

After the first boot, on the router, reserve a **fixed IP address** for the machine: you will write it in the configuration.

## 2. Prepare the workstation (once)

Any Linux machine works. It needs:

- Ansible and an SSH client, from the distribution's packages;
- `kubectl`, with the client version aligned with k3s;
- the collections listed in `ansible/requirements.yml` (`community.general`, for the `ufw` module):

```bash
ansible-galaxy collection install -r ansible/requirements.yml
```

- an SSH key in the home directory, copied to the node:

```bash
ssh-keygen -t ed25519
ssh-copy-id <user>@<node address>
```

The key is protected by a passphrase, which Ansible cannot ask for. Before using Ansible, in every new terminal, load it into the agent:

```bash
eval "$(ssh-agent -s)" && ssh-add
```

## 3. Configure

The configuration of your installation is a folder outside this repository, copied from the example:

```bash
mkdir -p ~/.config/homelab && cp -r ansible/inventory.example ~/.config/homelab/platform
```

Then edit the copy. The comments in the files explain each value:

- `hosts.yml`: address and user of each machine, and whether it is a laptop. The name written here is only an Ansible label: the node's name in the cluster is the machine's name.
- `group_vars/all.yml`: the home network and the list of hosted systems, both required. You can also override the k3s version and the kubeconfig path.

The folder holds no secrets, but it is the only copy of your settings: **keep a backup of it**.

## 4. Run the playbook

```bash
cd ansible
ansible-playbook -i ~/.config/homelab/platform site.yml -K
```

`-K` asks for the `sudo` password of the user on the node.

### Step by step

On a new machine, or to check that a configured one is aligned:

```bash
CONFIG=~/.config/homelab/platform
ansible -i $CONFIG all -m ping                          # does the connection work?
ansible-playbook -i $CONFIG site.yml --syntax-check     # is the syntax valid?
ansible-playbook -i $CONFIG site.yml -K --check --diff  # what would change, touching nothing
ansible-playbook -i $CONFIG site.yml -K                 # real run
```

In `--check` mode the steps that install k3s are skipped: this is normal.

## 5. Use the cluster from the workstation

The playbook saves the admin credentials in `~/.kube/config`, where `kubectl` finds them with no other settings.

```bash
kubectl get nodes
```

Every playbook run overwrites this file. If you use other clusters in the future, set `k3s_kubeconfig_path` in your configuration.

## What the playbook does

**Role `base`** (all machines)
- base packages;
- on a laptop (`base_laptop: true`), lid switch ignored, suspend and hibernation disabled;
- automatic security updates;
- SSH with keys only (it stops if the key has not been copied, to avoid locking yourself out);
- firewall: SSH, the Kubernetes API and Ingress reachable only from the home network.

**Role `k3s`**
- installs the version pinned in `ansible/roles/k3s/defaults/main.yml`, unless your configuration sets another;
- the `k3s_server` group acts as server, the `k3s_agent` group joins the cluster;
- to upgrade k3s, change the version, add the sha256 of its install script (the defaults file says how) and run the playbook again.

## Add a node

1. Install Ubuntu Server on the new machine (section 1) and copy the SSH key.
2. Add the machine under `k3s_agent` in the `hosts.yml` of your configuration.
3. Run the playbook again.

## Not covered

- **Data backups:** to be added before real data is loaded. Without backups, all of this rebuilds an empty system.
