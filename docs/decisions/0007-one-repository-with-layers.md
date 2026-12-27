# 0007: One repository with Terraform layers, and a modules repository later

**Status:** Superseded by [0008](0008-one-repository-per-kind-of-work.md) on 27 December 2026. Accepted 26 December 2026

## Context
Companies often keep reusable Terraform modules in one repository and the infrastructure
that uses them in another. We have one platform, one owner and nothing reused yet.

## Decision
Keep one repository, split into layers with separate state. Use community modules, pinned
to exact versions, for the VPC and EKS.

## Alternatives
| Option | Strength | Why not here |
|---|---|---|
| Separate modules and infrastructure repositories | Teams share modules and upgrade when ready | The modules repository would be almost empty |

## Consequences
- One change needs one review and one pipeline.
- Our own code cannot be versioned or reused separately yet.

## Revisit when
The shop services need the same registry and role. That code then becomes a versioned
module in its own repository.
