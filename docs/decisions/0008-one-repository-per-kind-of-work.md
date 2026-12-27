# 0008: One repository per kind of work

**Status:** Accepted, 27 December 2026. Replaces [0007](0007-one-repository-with-layers.md)

## Context
Infrastructure, cluster settings and shop code are different kinds of work. The owner wants
them clearly separated, as many companies do. AWS trusts the exact name and ID of `nauka`.

## Decision
Use one public repository for each kind of work: `nauka` for infrastructure, `nauka-gitops`
for what runs in the cluster, and `nauka-shop` for the shop. Add `nauka-terraform-modules`
when we have our own Terraform to reuse.

## Alternatives
| Option | Strength | Why not here |
|---|---|---|
| One repository with layers (0007) | One review and one pipeline per change | Mixes different kinds of work and their access |
| Create the modules repository now | Complete from the start | It would be empty |
| Rename `nauka` to `nauka-infra` | Clearer name | Locks the pipeline out until every AWS role is changed |

## Consequences
- Each repository has its own pipeline, reviewers and AWS permissions.
- A change that touches several repositories needs several pull requests, in the right order.
- Checks and branch protection must be set up in each repository.
- The image build role in `infra/access` must trust `nauka-shop` instead of `nauka`.

## Revisit when
Most changes need pull requests in more than one repository.
