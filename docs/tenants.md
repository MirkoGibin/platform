# Contract with the hosted systems

The cluster hosts several independent systems, called tenants. The platform owns the node, k3s and one namespace per tenant, and knows only each tenant's name, from the configuration of the installation. Everything inside a namespace belongs to that tenant's own repository. Why: [ADR-0001](adr/0001-multi-system-cluster.md).

## What the platform offers

- **One namespace per system,** named after it, with the NetworkPolicy `isolate-namespace`: pods accept ingress only from their own namespace and from `kube-system`, which hosts the Ingress controller. Egress is not limited ([ADR-0003](adr/0003-namespace-isolation-on-ingress-only.md)).
- **k3s** at a pinned version: the default in [`ansible/roles/k3s/defaults/main.yml`](../ansible/roles/k3s/defaults/main.yml), unless the installation sets another. `kubectl version` shows the running one.
- **Traefik as Ingress,** reachable from the home network only.
- **`local-path` storage:** volumes are directories on the node's disk. There are no backups.
- **Egress to the internet** from every pod.
- **Access to the Kubernetes API** from the home network.

## What the platform asks of each system

- Create objects only in its own namespace, and no cluster-scoped objects.
- Do not create the namespace. To get one, ask whoever runs the cluster to add the name to the `systems` list of their configuration ([ADR-0005](adr/0005-configuration-outside-the-repository.md)) and run the playbook.
- Declare CPU and memory limits for every pod. There is no ResourceQuota yet, so a pod without limits can slow down every other system.
- Bring its own secrets and its own deploy. The platform does not know about either.

Removing a name from the list does not delete its namespace. Deleting a namespace also deletes the system's data, so it is a manual and deliberate operation ([ADR-0004](adr/0004-the-playbook-never-deletes-a-namespace.md)).

## Known behaviour

**A new pod's first connections may be refused.** For its first few seconds, the network policy controller may reject a new pod's traffic to pods in an isolated namespace, including its own. Retry connections made at startup, with a short backoff, instead of failing on the first refusal.

## Known limit

While there is a single admin kubeconfig, the requests above are a convention, not an enforced permission: any holder of the kubeconfig can act in every namespace. [ADR-0002](adr/0002-gitops-direction.md) sets the direction that enforces them, with one Argo CD project per system.
