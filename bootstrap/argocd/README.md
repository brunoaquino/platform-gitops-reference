# Argo CD bootstrap

Apply this directory **once** on the cluster that reconciles (kind, or Shared Services).

Pinned install (used by `scripts/kind-up.sh`):

```bash
kubectl create namespace argocd
kubectl apply -n argocd --server-side --force-conflicts \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.5.1/manifests/install.yaml
kubectl apply -k bootstrap/argocd
```

What this folder adds on top of upstream:

| File | Role |
|---|---|
| `namespace.yaml` | `argocd` namespace (idempotent if already created) |
| `appproject.yaml` | Project `platform` — this repo only, three catalog namespaces plus `argocd` |
| `root-dev.yaml` | App-of-apps → `environments/dev` |
| `root-stg.yaml` | App-of-apps → `environments/stg` |
| `root-prod.yaml` | App-of-apps → `environments/prod` (no auto-sync) |

Do not commit a kubeconfig. Do not store the initial admin password in git. Read it from the cluster secret `argocd-initial-admin-secret` when you need the UI.

If you fork, replace `repoURL` in the three root Applications and in every child Application under `environments/`.
