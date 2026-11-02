# Shared Platform Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** This repository manages the node and the k3s cluster, and gives each hosted system an isolated namespace.

**Architecture:** The existing Ansible roles are imported with unchanged behaviour. A new `namespaces` role applies one Namespace and one NetworkPolicy per name in a list. `docs/tenants.md` is the contract with the hosted systems.

**Tech Stack:** Ansible, k3s, Bash, kubectl.

**Spec:** `docs/superpowers/specs/2026-11-02-shared-cluster-design.md`. Decisions: `docs/adr/0001-multi-system-cluster.md`, `docs/adr/0002-gitops-direction.md`.

## Global Constraints

- This plan drives this repository only. The source folder `../SCP/infra` is read, never changed.
- English everywhere: documents, comments, task names, commit messages. No mention of the workstation's operating system, in files or commit messages: not even in a first commit, because history counts.
- No secrets. No decisions, paths, manifests or data of hosted systems: only their names.
- Workstation terms to search for are in `~/.config/homelab/host-patterns.txt`, outside every repository. Never copy them into a tracked file: the search would find itself, and the terms would be published.
- **USER GATE** marks a step that needs the user: confirm before anything is applied to the cluster or published. Steps needing the SSH key and `sudo` password are run by the user.

## Review Focus

- **A translated handler name that no longer matches its `notify`:** the service would silently not restart. Pinned in Task 1 Step 3.
- **A task's behaviour changing during translation:** pinned in Task 1 Step 3, which compares both trees with names and comments ignored.
- **A name removed from `systems`:** the namespace and its data must stay. Pinned by the role having no delete path (Task 2 Step 3).
- **A second playbook run reporting changes:** would hide real drift. Pinned in Task 2 Step 6.
- **Pod traffic blocked by the node firewall:** a tenant would fail in a confusing way. Pinned by the egress check in Task 2 Step 1.

---

### Task 1: Import the node configuration

**Files:** create `ansible/` (from `../SCP/infra/ansible`), `.gitignore`, `README.md`, `CLAUDE.md`

- [ ] **Step 1: Copy** `../SCP/infra/ansible` to `ansible/` and `../SCP/infra/.gitignore` to `.gitignore`. Do not commit yet.
- [ ] **Step 2: Translate** comments, task names, play names, handler names, `notify` values and `fail_msg` texts to English. Remove every reference to the workstation's operating system. Keep host label `scp-jak`, file `10-scp.conf`, and all values.
- [ ] **Step 3: Verify the behaviour is unchanged.** Write a throwaway Python script in the session scratchpad, not in the repository. It loads each YAML file from both trees and compares them after dropping `name`, `notify`, `listen` and `fail_msg`. It also asserts that every `notify` in `ansible/` matches a handler name.
  Expected: no differences, every `notify` resolved.
- [ ] **Step 4: Write `README.md`** in English from `../SCP/infra/README.md`: node installation, workstation preparation on any Linux machine (Ansible, `community.general`, kubectl aligned with k3s, SSH key in `ssh-agent`), running the playbook step by step, adding a node, what is not covered. Remove the sentence saying cluster manifests will arrive here. Add an empty "Status" table: k3s version, last playbook run, namespaces.
- [ ] **Step 5: Write `CLAUDE.md`** in English: purpose of the repository, the rule that it knows only system names, the language and no-workstation-details rules, the three known problems from `../SCP/CLAUDE.md` (privilege escalation prompt, `--check` waiting for the node, SSH key passphrase), and "node configuration only through the playbook".
- [ ] **Step 6: Scan.**
  Run: `grep -rIiFf ~/.config/homelab/host-patterns.txt . --exclude-dir=.git`, and `grep -rIE '\b(il|della|sono|nodo|chiave)\b' ansible README.md CLAUDE.md`
  Expected: no output.
- [ ] **Step 7: Syntax.**
  Run: `cd ansible && ansible-playbook -i inventory.yml site.yml --syntax-check`
  Expected: `playbook: site.yml`.
- [ ] **Step 8: Commit** `feat: import node and k3s configuration`.
- [ ] **Step 9: USER GATE: dry run on the real node.** The user runs, from `ansible/`:
  ```bash
  eval "$(ssh-agent -s)" && ssh-add
  ansible-playbook -i inventory.yml site.yml -K --check --diff
  ```
  Expected: `failed=0`. Explain every reported change. If one comes from the import, stop and fix it. Changes from `get_url` or package state already present before the move are recorded in the report, not fixed.

### Task 2: Namespaces and isolation

**Files:** create `tests/check-tenancy.sh`, `ansible/roles/namespaces/tasks/main.yml`, `ansible/roles/namespaces/templates/namespace.yaml.j2`. Modify `ansible/site.yml`, `ansible/group_vars/all.yml`.

**Interfaces:** Produces namespaces `are-you-late` and `scp`, each with NetworkPolicy `isolate-namespace`.

- [ ] **Step 1: Write the check first.** `tests/check-tenancy.sh <namespace-a> <namespace-b>` uses `kubectl`, sets `set -euo pipefail`, and removes its pods with a `trap`. Pods are named `tenancy-check-*`. It starts a `busybox:1.37` pod running `httpd -f -p 8080` in namespace A, and asserts with `curlimages/curl:8.11.1` client pods (`curl --max-time 5`):
  - from namespace A to the server pod's IP: succeeds;
  - from namespace B to the server pod's IP: fails;
  - from namespace A to `https://example.com`: succeeds.
  Prints one `PASS`/`FAIL` line per assertion and exits non-zero on any failure.
- [ ] **Step 2: Run it.**
  Run: `KUBECONFIG=~/.kube/config tests/check-tenancy.sh are-you-late scp`
  Expected: FAIL, because the namespaces do not exist.
- [ ] **Step 3: Implement.**
  - `group_vars/all.yml` gets `systems: [are-you-late, scp]`.
  - The template renders a Namespace named `{{ item }}` and a NetworkPolicy `isolate-namespace` with `podSelector: {}`, `policyTypes: [Ingress]`, and one ingress rule whose `from` lists `podSelector: {}` and a `namespaceSelector` matching `kubernetes.io/metadata.name: kube-system`.
  - The role has one task, looped over `systems`: `ansible.builtin.command: k3s kubectl apply -f -` with `stdin: "{{ lookup('ansible.builtin.template', 'namespace.yaml.j2') }}"`, `changed_when` true only if an output line lacks `unchanged`, and `when: not ansible_check_mode`. It has no delete path.
  - `site.yml` gets a final play on `k3s_server`, `become: true`, with the role.
- [ ] **Step 4: Syntax.** Same command as Task 1 Step 7. Expected: `playbook: site.yml`.
- [ ] **Step 5: USER GATE: apply.** The user runs `ansible-playbook -i inventory.yml site.yml -K`. Expected: `failed=0`, and the `namespaces` task `changed`.
- [ ] **Step 6: Idempotence.** The user runs the same command again. Expected: the `namespaces` task `ok`, not `changed`.
- [ ] **Step 7: Run the check.** Same command as Step 2.
  Expected: three `PASS` lines, exit 0, and `kubectl get pods -A | grep tenancy-check` shows nothing. If egress fails, stop: the node firewall needs a spec change.
- [ ] **Step 8: Commit** `feat: isolated namespace per hosted system`.

### Task 3: Contract, status and publication

**Files:** create `docs/tenants.md`. Modify `README.md`.

- [ ] **Step 1: Write `docs/tenants.md`** with the content of spec §4, including the known limit.
- [ ] **Step 2: Fill the "Status" table** in the README with real values: `v1.37.1+k3s1`, the date of the last run, `are-you-late`, `scp`. Commit `docs: tenant contract and cluster status`.
- [ ] **Step 3: Scan the history.**
  Run: `for c in $(git rev-list --all); do git grep -IiFf ~/.config/homelab/host-patterns.txt $c; git grep -IE 'ROUTE_CONFIG=|PUSH_TOKEN=' $c; done; git log --all --format=%B | grep -iFf ~/.config/homelab/host-patterns.txt`
  Expected: no output.
- [ ] **Step 4: USER GATE: create the remote.** After confirmation: `gh repo create MirkoGibin/platform --private --source . --push`. Expected: `gh repo view MirkoGibin/platform --json visibility` shows `PRIVATE`.
- [ ] **Step 5: USER GATE: board.** The user runs `gh auth refresh -s project`. Then `gh project create --owner MirkoGibin --title homelab`, and open issues for work not yet done, starting with "Install Argo CD" (ADR-0002). Add them to the board.
