# 0002: Everything runs in Mumbai (`ap-south-1`)

**Status:** Accepted, 25 December 2026

## Context
The cluster is created daily and used interactively, so both price and response time
matter. Moving later means rebuilding the permanent layer, including logins and orders.

## Decision
Use `ap-south-1` for every layer.

## Alternatives
| Option | Strength | Why not here |
|---|---|---|
| N. Virginia (`us-east-1`) | About 7% cheaper for the base cluster, 17% for a g5.xlarge | Saves about $2 a month at 88 hours, with much slower round trips from India |

## Consequences
- The base cluster costs about $0.36 an hour on-demand, before extra nodes, disks and tax.
- GPU work in step 4 costs $1.208 an hour for a g5.xlarge instead of $1.006.

## Revisit when
GPU hours become the largest part of the bill.
