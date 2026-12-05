# Rivergate Helm charts

Charts are published from `charts/`. The `rivergate-operator` chart installs the namespace-scoped Kubernetes Operator, its service account and RBAC, and the CRDs required by Rivergate workload secret delivery.

```sh
helm lint charts/rivergate-operator
helm template rivergate-operator charts/rivergate-operator \
  --namespace rivergate-sync \
  --set rivergate.serverURL=https://rivergate.example.com
```

See the sibling [`rivergate-operator` guide](../rivergate-operator/README.md) for workload identity setup, permission boundaries, upgrade steps, and live verification guidance.
