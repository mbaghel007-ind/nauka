# 0001: GitHub is the source of truth, and GitLab CI runs in parallel

**Status:** Accepted, 25 December 2026

## Context
We want working knowledge of both GitHub Actions and GitLab CI. Argo CD follows one Git
repository. If two pipelines write image tags to it, they overwrite each other.

## Decision
GitHub holds the repository and its pipeline updates image tags. GitHub Actions pushes the
code to GitLab, where GitLab CI runs the same build, test, scan and sign steps. A single
variable decides which pipeline may write tags.

## Alternatives
| Option | Strength | Why not here |
|---|---|---|
| GitLab only | One product for code, CI and registry | Less visible to recruiters, and we would skip Actions |
| GitHub only | Simplest | No GitLab experience |
| GitLab pulls from GitHub | Built in | Part of GitLab's paid tiers |

## Consequences
- Every pipeline change is made twice. That is the price of learning both.
- GitLab results do not block a GitHub pull request.

## Revisit when
The platform is stable. Then we move tag updates to GitLab for a while and write up the
migration.
