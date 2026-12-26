# 0003: Only pipelines change AWS, with a separate role for each job

**Status:** Accepted, 25 December 2026

## Context
Every change must go through a pipeline. A pipeline cannot log in to AWS until AWS trusts
it, and a nightly destroy cannot wait for someone to approve it.

## Decision
A small CloudFormation stack, deployed once by the owner, creates the state bucket and the
first three roles. The pipeline creates everything else, using one role per kind of job.

| Role | Used by | Approval |
|---|---|---|
| `seed-plan` | Pull requests; reads Terraform state only | No |
| `seed-read` | Plans on main and the nightly drift check | No |
| `seed-access` | `infra/access`, which holds the roles below | Yes |
| `ci-foundation-apply` | `infra/foundation` | Yes |
| `ci-cluster-create` | Daily create | Yes |
| `ci-cluster-destroy` | Daily destroy; may only read and remove | No |
| `ci-build` | Image push from main | No |

Each `ci-` role and `seed-access` has its own GitHub environment, so AWS can tell the jobs
apart. An approval is bound to the SHA-256 of the saved plan, so the file cannot be swapped.

## Alternatives
| Option | Strength | Why not here |
|---|---|---|
| One admin role with approval | Simplest | Blocks an unattended destroy, so a forgotten cluster keeps billing |
| Least privilege everywhere now | Strongest | Many failed runs while we find each missing permission |
| AWS access keys in GitHub | No one-time setup | Long-lived secrets, which this project forbids |

## Consequences
- The repository must be public: GitHub Free, Pro and Team only offer required reviewers there.
- `seed-access` and `ci-cluster-create` are effectively admin. Approval on main protects them.
- Changing the CloudFormation stack is the one change made from a laptop.
- `seed-plan` and `seed-read` tell jobs apart only by pull request or main.

## Revisit when
The first live run shows which rights `ci-cluster-create` really needs.
