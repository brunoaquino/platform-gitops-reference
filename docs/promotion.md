# Promotion DEV → STG → PROD

Promotion is a git operation. The cluster pulls the result. CI does not apply.

I am not attaching a lead time. This document is the contract, not a measured SLA.

## What moves

| Artifact | DEV | STG | PROD |
|---|---|---|---|
| Chart / overlay source | `main` | same commit as DEV when possible | same commit as STG |
| Image | tag allowed (`6.7.1`) | **digest only** | **digest only** |
| Replicas / PDB | 1, no PDB | 2, PDB optional | 2, PDB required |
| Argo CD sync | automated + selfHeal | automated + selfHeal | **manual** |
| Prune | on | on | **off** |

The digest is the unit of promotion. A tag that moved under you is not a promotion.

## Path

```
DEV auto-sync
    │
    │  PR: copy digest from values-dev.yaml → values-stg.yaml
    │      (and bump environments/stg if the child app pins a revision)
    ▼
STG auto-sync after merge
    │
    │  PR: copy digest → values-prod.yaml
    │      required review
    ▼
PROD: merge, then Sync in Argo CD
```

Do not rebuild the image for STG or PROD. Rebuild is a new DEV candidate.

## How I expect a PR to look

1. Title: `promote catalog-api <digest-prefix> to stg` (or `to prod`).
2. Diff should be values and, if needed, the child Application `targetRevision`. Not a rewrite of the chart.
3. PROD PR lists who ran the smoke check on STG. I do not invent that check here — say what you actually ran.

## Sync waves

Child Applications set `argocd.argoproj.io/sync-wave`:

- `0` — `platform-guardrails` (quota and NetworkPolicy exist before pods).
- `1` — `catalog-api`.

If the workload lands first, a default-deny policy can race the first rollout. Wave order is the cheap fix.

## kind versus AWS

On kind, DEV/STG/PROD are namespaces on one API server. Promotion still uses three PRs so the *habit* is correct.

On AWS I would register three clusters (or three accounts) and change `destination.server` on the child Applications. The folders stay. The blast radius changes. That extra account cost is the point — see the README trade-off table.

## Rollback

Revert the PR that promoted the digest. STG self-heals. PROD needs a Sync after the revert because automated sync is off.

A `kubectl rollout undo` on PROD without a git revert is a lie I will have to undo later.

## Out of scope

- Canary / Argo Rollouts.
- Image signing verification at admission (right idea, different repo).
- Automatic promote-on-green. I want a human between STG and PROD until a real SLO exists.
