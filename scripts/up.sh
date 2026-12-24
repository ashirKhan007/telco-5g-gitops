#!/usr/bin/env bash
# Installs Argo CD in the current cluster, then lets it deploy the platform from Git.
set -euo pipefail
cd "$(dirname "$0")/.."
ARGOCD_VERSION=v3.6.7
REVISION=${REVISION:-main}

kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -n argocd --server-side --force-conflicts \
  -f "https://raw.githubusercontent.com/argoproj/argo-cd/$ARGOCD_VERSION/manifests/install.yaml"
kubectl -n argocd rollout status deployment/argocd-server deployment/argocd-repo-server --timeout=5m
sed -e "s|targetRevision: main|targetRevision: $REVISION|" -e "s|value: main|value: $REVISION|" bootstrap.yaml | kubectl apply -f -

for app in open5gs ueransim-gnb monitoring kube-triage; do
  echo "Waiting for $app"
  timeout 60 bash -c "until kubectl -n argocd get application $app >/dev/null 2>&1; do sleep 2; done"
  kubectl -n argocd wait "application/$app" --for=jsonpath='{.status.health.status}'=Healthy --timeout=12m
done
kubectl -n argocd get applications
