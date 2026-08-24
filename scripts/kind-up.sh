#!/usr/bin/env bash
# Bootstrap a kind cluster and Argo CD for this reference.
# Does not write a kubeconfig into the repo. kind updates the default user kubeconfig.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLUSTER_NAME="${CLUSTER_NAME:-gitops-ref}"
ARGOCD_VERSION="${ARGOCD_VERSION:-v3.5.1}"

need() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "missing required command: $1" >&2
    exit 1
  fi
}

need docker
need kind
need kubectl

if kind get clusters 2>/dev/null | grep -qx "${CLUSTER_NAME}"; then
  echo "kind cluster ${CLUSTER_NAME} already exists"
else
  kind create cluster --config "${ROOT}/bootstrap/kind/cluster.yaml"
fi

kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -

echo "installing Argo CD ${ARGOCD_VERSION} (pinned)"
kubectl apply -n argocd --server-side --force-conflicts \
  -f "https://raw.githubusercontent.com/argoproj/argo-cd/${ARGOCD_VERSION}/manifests/install.yaml"

echo "waiting for Argo CD deployments"
kubectl -n argocd wait --for=condition=available deploy --all --timeout=300s

kubectl apply -k "${ROOT}/bootstrap/argocd"

cat <<EOF

Argo CD is installed. Root Applications point at
https://github.com/brunoaquino/platform-gitops-reference.git
If you forked, edit repoURL before expecting a sync.

UI (TLS, self-signed):
  kubectl -n argocd port-forward svc/argocd-server 8080:443

Initial admin password lives in the cluster, not in git:
  kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
  echo

PROD roots do not auto-sync. In the UI, Sync platform-guardrails-prod then catalog-api-prod.

Tear down: ./scripts/kind-down.sh
EOF
