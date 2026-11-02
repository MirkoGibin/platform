# platform

Describes the node and the k3s cluster and brings them to the desired state. It gives each hosted system an isolated namespace.

Design: [docs/superpowers/specs/2026-11-02-shared-cluster-design.md](docs/superpowers/specs/2026-11-02-shared-cluster-design.md). Decisions: [docs/adr/](docs/adr/).

## Rules

- **This repository knows only the names of the hosted systems.** No decisions, paths, manifests or data of a system: those live in that system's repository. A spec here drives this repository only.
- **Node configuration only through the playbook,** never by hand on the server.
- **Language:** documents, comments, Ansible task names and commit messages in English.
- **No workstation details** in files, commit messages or issues: the workstation is any Linux machine. The terms to search for are in `~/.config/homelab/host-patterns.txt`, outside every repository. Never copy them into a tracked file.
- **Never in the repository:** kubeconfig, cluster tokens, private SSH keys, any other secret.

## Commands

```bash
cd ansible
ansible-playbook -i inventory.yml site.yml --syntax-check
ansible-playbook -i inventory.yml site.yml -K --check --diff   # dry run
ansible-playbook -i inventory.yml site.yml -K                  # real run
```

## Known problems

- **Ubuntu 25.10+ ships sudo-rs:** Ansible times out waiting for the privilege escalation prompt. The fix is already in `inventory.yml`: `ansible_become_exe: /usr/bin/sudo.ws`.
- **`--check` stuck or failing on "Wait for the server node to be ready":** in check mode commands do not run. Tasks that need k3s installed must have `when: not ansible_check_mode`, and the read of the installed version `check_mode: false`.
- **SSH key passphrase:** Ansible cannot ask for it. Unlock the key first with `ssh-agent` or `keychain`.
