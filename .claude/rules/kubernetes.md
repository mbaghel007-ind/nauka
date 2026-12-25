---
paths:
  - "gitops/**"
---
# Kubernetes and GitOps
- Everything here is applied by Argo CD. Order matters: use sync waves for CRDs first.
- Check fields against the CRD at the pinned version.
- Traffic enters through Gateway API resources, not Ingress.
- PodDisruptionBudgets use `maxUnavailable: 1`, so one replica never blocks a node drain.
