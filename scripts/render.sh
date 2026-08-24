#!/usr/bin/env bash
# Render Helm and Kustomize. No cluster, no kubeconfig, no secrets.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${ROOT}/tmp-render"

need() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "missing required command: $1" >&2
    exit 1
  fi
}

need helm
need kubectl

rm -rf "${OUT}"
mkdir -p "${OUT}"

for env in dev stg prod; do
  helm template catalog-api "${ROOT}/apps/catalog-api" \
    -f "${ROOT}/apps/catalog-api/values.yaml" \
    -f "${ROOT}/apps/catalog-api/values-${env}.yaml" \
    --namespace "catalog-${env}" \
    > "${OUT}/catalog-api-${env}.yaml"

  kubectl kustomize "${ROOT}/apps/platform-guardrails/overlays/${env}" \
    > "${OUT}/guardrails-${env}.yaml"

  kubectl kustomize "${ROOT}/environments/${env}" \
    > "${OUT}/environment-${env}.yaml"
done

kubectl kustomize "${ROOT}/bootstrap/argocd" > "${OUT}/bootstrap-argocd.yaml"

echo "rendered ${OUT}"
ls -1 "${OUT}"
