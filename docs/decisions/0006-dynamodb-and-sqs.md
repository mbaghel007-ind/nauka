# 0006: Orders live in DynamoDB, with SQS between services

**Status:** Accepted, 25 December 2026

## Context
Orders must survive the daily destroy without a database that bills around the clock.

## Decision
Store orders in DynamoDB with on-demand billing, and queue them in SQS.

## Alternatives
| Option | Strength | Why not here |
|---|---|---|
| RDS PostgreSQL, always on | The database most companies use | About $18 a month, and needs a permanent VPC |
| RDS restored daily from a snapshot | Cheaper, practises recovery | Slows every start, and each restore must work |

## Consequences
- Close to $0 a month at our usage, and no database password: Pod Identity gives access.
- Queries must be designed up front. There are no joins.
- No relational database experience from the shop itself. A later RDS drill covers restore,
  failover and a schema migration.

## Revisit when
The shop needs queries that DynamoDB handles badly.
