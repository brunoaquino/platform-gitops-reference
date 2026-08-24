# ADR 0001 — Helm and Kustomize under pull GitOps

- Status: accepted
- Date: 2026-08-24
- Decider: Bruno Carvalho de Aquino

## Context

I needed one public reference that a Head of Platform can read in a few minutes: how applications and cluster policy reach DEV, STG, and PROD without a laptop kubeconfig.

The previous habit — a Terraform repo here, a Helm dump there — did not survive as a system. Those repos were deleted. I am not pointing at them. The failure was the *split*: nobody could say what the desired state of an environment was, because it lived in two histories that did not promote together.

Three packaging/delivery questions keep getting collapsed into one:

1. How do I version a *product* (image, probes, replicas)?
2. How do I version *policy around* that product (quota, NetworkPolicy, limits)?
3. Who applies it — a pipeline with cluster credentials, or the cluster pulling git?

## Options

### A — Helm only

Charts are a real distribution unit: version, values schema, dependency. That is the right shape for `catalog-api`.

They are the wrong shape for cluster law. A LimitRange inside every app chart means every team copies a different quota, or forks the chart to tighten PROD. Reviewers then review product and policy in the same PR for the wrong reason.

### B — Kustomize only

Overlays are honest about patches. DEV/STG/PROD as directories is easy to teach. Policy belongs here.

A non-trivial application in pure Kustomize becomes a pile of strategic-merge patches on Deployment fields that Helm already parameterizes. Third-party software still ships as charts. I would end up vendoring charts and then overlaying them — Helm, with extra steps.

### C — Push pipeline (`kubectl apply` / `helm upgrade` from GitHub Actions)

CI already builds and scans. Giving it `kubectl` on PROD is convenient and wrong. The pipeline becomes the control plane. A leaked Actions token is a leaked cluster. Drift after a hotfix on Friday does not self-heal. The git history says one thing; the API server says another until someone remembers to apply.

Push still has a place: image build, chart lint, `helm template`, `kustomize build`. Those do not need a kubeconfig.

### D — Helm + Kustomize, Argo CD pull (chosen)

- Helm versions the workload (`apps/catalog-api`).
- Kustomize versions the overlay (`apps/platform-guardrails`).
- Argo CD app-of-apps watches `environments/<env>`. The cluster pulls. DEV/STG auto-sync. PROD syncs after review.

Two languages is a cost I accept. One language that pretends to be both is a cost I have already paid.

## Decision

Keep both packaging tools. Deliver with Argo CD pull GitOps. Do not apply STG/PROD from CI.

App-of-apps is the seam: one root Application per environment, child Applications declare source type (Helm vs directory). Promotion is a PR that changes `environments/stg` or `environments/prod`, usually the image digest in values. See [promotion.md](../promotion.md).

## Consequences

- Reviewers must read Helm *and* Kustomize. The ADR is the onboarding, not a wiki page that drifts.
- Forks must replace `repoURL`. I will not paper over that with a private generator.
- kind uses namespaces as stand-ins. Anyone who treats that as multi-account isolation has not read the README.
- PROD has automated sync off. That is friction. It is cheaper than prune-from-main deleting a hotfix that was not committed.
- I still need a secrets controller in a real platform. This repo will not grow a fake SealedSecret.

## What I would not do

- Install Flux next to Argo CD “for flexibility”.
- Put NetworkPolicy inside the application chart so “everything is Helm”.
- Use `:latest` past DEV.
- Claim a deploy lead time I have not measured.
