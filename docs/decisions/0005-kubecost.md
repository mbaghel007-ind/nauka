# 0005: Kubecost for cost reporting inside the cluster

**Status:** Accepted, 25 December 2026

## Context
We want to see what each namespace and service costs. The cluster is small and destroyed
every day. This project is also for learning the tools companies use.

## Decision
Run Kubecost 3 only, because companies use it and we want hands-on experience with it.

## Alternatives
| Option | Strength | Why not here |
|---|---|---|
| OpenCost | Open source, requests about 0.1 GiB, uses our Prometheus | Lighter and a better fit for this cluster, but not the experience we want |
| OpenCost, with Kubecost as a switch | Cheap by default, allows comparison | Two tools to maintain for one job |

## Consequences
- Requests at least 3.4 GiB of memory and its own database: roughly $4 to $8 a month at
  88 hours, plus disks.
- History is lost with each daily destroy unless we find a supported way to keep it.
- AWS Billing and the budget alerts stay the source of truth for real spending.

## Revisit when
Its memory forces an extra node, or the lost history makes its reports useless.
