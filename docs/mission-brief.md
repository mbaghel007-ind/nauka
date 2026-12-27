# Mission brief: step 2

Handover from the planning chat, 25 December 2026. Read `CLAUDE.md` and
`docs/roadmap.md` first. Versions below were read from each project's own source on that
date. Check again before relying on them.

## Goal
An enterprise-style platform on EKS that the owner can run, break, repair and defend in
an interview. Everything after the first install goes through Git.

## Agreed with the owner
- Cluster is created and destroyed daily to save money
- GitHub is the main host; GitLab CI runs the same steps (decision 0001)
- A small custom shop is the sample application
- Development happens on Windows with Git Bash

## Confirmed on 25 December 2026
Mumbai (0002), pipeline-only changes with separate roles (0003), Istio ambient (0004),
Kubecost only (0005), DynamoDB and SQS (0006). Reasons are in `docs/decisions/`.

## Design
- `infra/bootstrap` (once, by the owner): CloudFormation for the state bucket, GitHub login
  and the first three roles
- `infra/access` (permanent, free): one keyless role per pipeline job
- `infra/foundation` (permanent, nearly free): Cognito, ECR, DynamoDB, SQS, S3 for logs and
  traces, budget alerts
- `infra/cluster` (daily): VPC, EKS, Karpenter IAM, one role per workload through Pod
  Identity, Argo CD, and one root Application
- `gitops/` (not written): `root-app` holds the root Application, `root` renders one Argo CD
  Application per add-on using sync waves, `addons` holds Helm values, plus our own charts
- Shop (not written): web and catalog in Node, orders and a fulfilment worker in Python.
  Namespaces `shop-dev` and `shop-prod`, canaries judged by Prometheus, KEDA on SQS

## Versions found
| Component | Version | Note |
|---|---|---|
| EKS | 1.36 | 1.37 exists; 1.34 is in paid extended support |
| Terraform / AWS provider | 1.17.3 / 6.75.0 | |
| Modules eks / vpc / eks-pod-identity | 21.31.0 / 6.9.0 / 2.12.0 | |
| Karpenter | 1.15.5 | Supports Kubernetes 1.36 |
| Argo CD chart | 10.20.14 | App 3.6.7 |
| Argo Rollouts chart | 2.44.2 | Gateway API plugin 0.18.0 |
| Istio | 1.32.2 | Charts: `https://blob.istio.io/istio-release/charts` |
| Gateway API CRDs | 1.7.1 | |
| AWS Load Balancer Controller | 3.8.0 | |
| kube-prometheus-stack | 96.9.5 | |
| Loki / Tempo charts | 22.6.1 / 3.2.2 | Now in `grafana-community/helm-charts` |
| Alloy chart | 1.17.0 | |
| OpenTelemetry collector chart | 0.185.0 | Runs the ADOT image, 0.52.0 |
| KEDA / Kyverno / External Secrets | 2.21.2 / 1.20.0 / 3.0.0 | App versions; check chart versions |
| Kubecost chart | 3.3.2 | |

## Traps already found
- GitHub repositories created after 15 July 2026 put numeric owner and repository IDs in
  the OIDC subject. Trust policies in older tutorials fail. We accept only the new form.
- Tempo 3 removed the ingester and compactor. Older values files do not work.
- Loki's `SingleBinary` mode is now called `Monolithic`.
- Collector exporters were renamed: `otlp_grpc`, `otlp_http`, `prometheus_remote_write`.
- Istio's webhook needs port 15017 open from the EKS control plane. It is in `main.tf`.
- Before destroying the cluster, delete the root Application and wait for load balancers and
  Karpenter nodes to go. Otherwise they keep billing and block the VPC deletion.

## State of the Terraform
- `infra/bootstrap`, `infra/access` and `infra/foundation` pass `scripts/check.sh`, on the
  laptop and in GitHub Actions. All three have been created in AWS.
- `infra/cluster` holds the network only. The rest waits in `infra/cluster/draft` and moves
  up piece by piece. It cannot validate yet: `argocd.tf` reads `gitops/` files that do not exist.
  Its `opencost` identity must be replaced with what Kubecost needs.
- `ci-cluster-destroy` was written before the cluster has a plan. Check its rights in item 4.
- Creating shop users will be a manual workflow, added with the shop.

## Order of work
Finish and check each one before starting the next.
1. `infra/access`, `infra/foundation`, their pipeline and `scripts/bootstrap.sh`.
2. The owner creates the GitHub repository and AWS access, then runs the bootstrap.
3. `gitops/` in small groups: core, Istio, observability, then policy and cost.
4. `infra/cluster`, with start and destroy workflows in GitHub Actions.
5. The shop, one service at a time, then canary releases.
6. Image scanning, SBOMs, signing, Renovate, and the same gates in GitLab CI.
7. First live run. Fix what breaks and write it up.
