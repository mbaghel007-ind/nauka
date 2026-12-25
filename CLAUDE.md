# nauka

An enterprise-style platform on Amazon EKS, built to learn from and to show employers.
The owner is a DevOps engineer with 10 years of experience who is new to Claude:
be direct about infrastructure, explain Claude features when they first come up.

Status and next steps: @docs/roadmap.md

## Rules
- Git is the only way to change the cluster. Never run `kubectl apply/delete/edit`,
  `helm install/upgrade` or `terraform apply/destroy`. Change files; the pipelines and
  Argo CD do the rest. Reading (`get`, `describe`, `logs`, `plan`) is fine.
- Never put secrets, keys or account IDs in files. Secrets live in AWS and arrive
  through External Secrets. CI reaches AWS through OIDC, never access keys.
- Look up current versions and API fields before using them. Do not trust memory for
  chart versions, CRD fields or AWS limits. Pin exact versions.
- Say what each paid AWS resource costs before adding it. The cluster is created and
  destroyed daily, so anything that must survive goes in the permanent layer.
- Record any choice between tools in `docs/decisions/` with `/decision`.
- Say plainly what was not tested.

## Conventions
- Region `ap-south-1`. Environments `dev` and `prod` are namespaces in one cluster.
- GitHub is the source of truth. GitLab CI runs the same steps; only one pipeline may
  write image tags at a time.
- Every workload has requests, probes, a PodDisruptionBudget, a non-root user and its
  own IAM role through EKS Pod Identity.
- Shell scripts use LF line endings. The owner works on Windows.
- Small commits, one purpose each: `feat:`, `fix:`, `docs:`, `chore:`.

## Before saying something is done
Run `/preflight` and report its real output.
