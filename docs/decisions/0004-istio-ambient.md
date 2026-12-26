# 0004: Istio in ambient mode

**Status:** Accepted, 25 December 2026

## Context
We want encrypted service traffic, rules for who may call whom, and traffic splitting for
canary releases, on a small cluster.

## Decision
Run Istio in ambient mode, with a waypoint proxy only where HTTP features are needed.

## Alternatives
| Option | Strength | Why not here |
|---|---|---|
| Istio sidecars | Most widely used, supports every feature | A proxy in every pod, restarts to join or upgrade, awkward for jobs and workers |

## Consequences
- At our size it saves about 0.5 vCPU of requests and no memory. The gain grows with pods.
- Canary traffic splitting needs a waypoint in each shop namespace.
- `EnvoyFilter` is not supported, and Istio calls ambient stable for single clusters only.

## Revisit when
We need several clusters, or a feature that only sidecars have.
