# platform-gitops-reference

One GitOps control plane. Argo CD app-of-apps. Helm for the packaged workload. Kustomize for the cluster overlay. Promotion is a pull request, not a laptop `kubectl`.

I am **Bruno Carvalho de Aquino**. I kept seeing the same failure mode: one cluster, deploys from whoever had kubeconfig, no environment boundary. The bill looked cheap. The blast radius was not.

This repository is the delivery layer those split Terraform/Helm dumps were trying to become. Those repos were deleted. I am not pretending they still exist. The idea they failed to express lives here, as one system.

This is a **reference**, not a measured production case. I do not invent lead times or incident counts.

## Problem

- Manual deploys. The live cluster is whoever last applied YAML.
- No isolation. Staging and production share fate the first time a apply goes to the wrong context.
- No standard. Each team invents a chart, a folder, a pipeline. Review becomes archaeology.
- Push pipelines that hold cluster credentials. CI becomes a second control plane, and a leaked token is a leaked cluster.

## Constraints

- Must run on **kind** or on a **generic Kubernetes cluster**. No cloud account is required to read or try this.
- No kubeconfigs, tokens, or secrets in git. Argo CD's initial admin password is generated in-cluster; it is not a file here.
- Helm **and** Kustomize stay. The [ADR](docs/adr/0001-helm-kustomize-pull-gitops.md) explains why I refused to pick only one.
- CI may build, scan, and render. CI does not `kubectl apply` to STG or PROD.
- Environments are DEV → STG → PROD. On kind they are namespaces. In AWS they should be accounts (or at least clusters). Same promotion contract, different blast radius.

## Topology

On kind, three namespaces stand in for three environments. On a real platform I would not share a cluster between STG and PROD — the extra account cost is the price of a smaller blast radius.

```mermaid
flowchart TB
  subgraph git [This repository]
    helmChart["apps/catalog-api<br/>Helm chart"]
    kustBase["apps/platform-guardrails<br/>Kustomize overlays"]
    envDev["environments/dev"]
    envStg["environments/stg"]
    envProd["environments/prod"]
    helmChart --> envDev
    kustBase --> envDev
    envDev -->|"PR: pin image digest"| envStg
    envStg -->|"PR + required review"| envProd
  end

  subgraph cluster ["kind or generic cluster"]
    argocd["Argo CD<br/>app-of-apps"]
    nsDev["catalog-dev"]
    nsStg["catalog-stg"]
    nsProd["catalog-prod"]
  end

  envDev -->|pull| argocd
  envStg -->|pull| argocd
  envProd -->|pull| argocd
  argocd --> nsDev
  argocd --> nsStg
  argocd --> nsProd
```

Intended AWS shape — not provisioned by this repo:

```mermaid
flowchart LR
  subgraph shared [Shared Services]
    argocdAWS["Argo CD"]
  end
  subgraph accDev [Account DEV]
    eksDev["cluster"]
  end
  subgraph accStg [Account STG]
    eksStg["cluster"]
  end
  subgraph accProd [Account PROD]
    eksProd["cluster"]
  end
  argocdAWS --> eksDev
  argocdAWS --> eksStg
  argocdAWS --> eksProd
```

Cluster provisioning (EKS, node IAM, OIDC) is out of scope. This repo owns **desired state after the cluster exists**.

## Layout

```
apps/catalog-api/                 Helm workload (podinfo as a stand-in API)
apps/platform-guardrails/         Kustomize: quota, limit range, NetworkPolicy
bootstrap/argocd/                 Namespace, AppProject, three root Applications
bootstrap/kind/                   Single-node kind cluster spec
environments/{dev,stg,prod}/      Child Applications consumed by app-of-apps
docs/adr/                         Why Helm + Kustomize + pull GitOps
docs/promotion.md                 DEV → STG → PROD contract
scripts/kind-up.sh                Local path
```

- **Helm** versions a product: image, probes, replicas, PDB in PROD.
- **Kustomize** versions *policy around* the product. Quotas and default-deny do not belong inside the app chart — the chart would then carry cluster law that every team copies wrong.
- **App-of-apps** is the only object you apply by hand (once). Everything else converges from git.

## Trade-offs

| Choice | I accepted | I refused |
|---|---|---|
| Helm + Kustomize | Two packaging languages. Reviewers must know both. | A single tool that lies about what it is good at. |
| Argo CD pull | Cluster credentials stay in the cluster. Drift self-heals in DEV/STG. | Push `kubectl` from GitHub Actions into PROD. |
| Namespaces on kind | Cheap lab. Shared failure domain. | Pretending the lab *is* multi-account. |
| Accounts/clusters in AWS | Higher bill, more IAM, slower bootstrap. | One account with tags and hope. |
| Manual sync on PROD | A human still clicks (or a PR still merges) before live changes. | Auto-sync prune on production from `main`. |
| Image digest in STG/PROD | Promotion copies a digest, not a floating tag. | `:latest` past DEV. |

Multi-account cost versus blast radius is the same argument I make on the architecture side of this portfolio. Isolation is not free. Shared fate is more expensive the first time it pages you.

## Promotion

Documented in [docs/promotion.md](docs/promotion.md). Short version:

1. DEV auto-syncs `environments/dev`. Floating tags are allowed here only.
2. STG receives a PR that copies the **image digest** that ran in DEV. Auto-sync after merge.
3. PROD receives a second PR, required review, **manual** Argo CD sync. Automated prune is off.

The same git commit of the chart can ride all three environments. What changes is `values-<env>.yaml` and the Kustomize overlay.

## Try it locally (kind)

You need Docker, [kind](https://kind.sigs.k8s.io/), and `kubectl`. Helm is optional for `make render`.

```bash
./scripts/kind-up.sh
```

The script:

1. Creates cluster `gitops-ref` from `bootstrap/kind/cluster.yaml`.
2. Installs Argo CD **v3.5.1** (pinned; not `stable`).
3. Applies `bootstrap/argocd` — AppProject plus three root Applications.
4. Prints how to port-forward the UI and how to read the in-cluster initial password.

Argo CD pulls this public GitHub repository. If you forked, change every `repoURL` before apply.

Tear down:

```bash
./scripts/kind-down.sh
```

Render without a cluster (what CI does):

```bash
make render
```

## Generic cluster

This repo does not ship a kubeconfig and does not assume a cloud vendor.

1. Install Argo CD v3.5.1 into namespace `argocd` on the cluster that should *reconcile* (often Shared Services).
2. `kubectl apply -k bootstrap/argocd`.
3. Point child Application `destination.server` at the registered cluster URL if DEV/STG/PROD are not the same API server. On kind they are `https://kubernetes.default.svc`.
4. Do not commit the kubeconfig you used for step 1–2.

## What this is not

- Not an EKS module. Not Terraform.
- Not Flux, and not Argo Rollouts. Progressive delivery is a different repo.
- Not a promise of SLOs or deploy lead time. I have not measured this lab as a product.
- Not a place for secrets. If you need them, use a secrets controller and *references*, not files in this tree.

## License

Apache-2.0. Copyright 2026 Bruno Carvalho de Aquino.
