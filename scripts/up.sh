#!/usr/bin/env bash
# Installs Argo CD in the current cluster, then lets it deploy the platform from Git.
set -euo pipefail
cd "$(dirname "$0")/.."
ARGOCD_VERSION=v3.6.7
REVISION=${REVISION:-main}

kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -n argocd --server-side --force-conflicts \
  -f "https://raw.githubusercontent.com/argoproj/argo-cd/$ARGOCD_VERSION/manifests/install.yaml"
# The ueransim-gnb chart 0.2.6 has an autoscaler that points at a StatefulSet, but the chart creates a
# Deployment. It never scales anything (maximum is 1), so do not let it mark the application as broken.
kubectl -n argocd patch configmap argocd-cm --type merge -p '{"data":{"resource.customizations.health.autoscaling_HorizontalPodAutoscaler":"hs = {}\nhs.status = \"Healthy\"\nreturn hs\n"}}'
# Argo CD does not report the health of an Application by default. The sync waves in apps/ need it.
kubectl -n argocd patch configmap argocd-cm --type merge -p '{"data":{"resource.customizations.health.argoproj.io_Application":"hs = {}\nhs.status = \"Progressing\"\nif obj.status ~= nil and obj.status.health ~= nil and obj.status.health.status ~= nil then\n  hs.status = obj.status.health.status\nend\nreturn hs\n"}}'
kubectl -n argocd rollout status deployment/argocd-server deployment/argocd-repo-server --timeout=5m
sed -e "s|targetRevision: main|targetRevision: $REVISION|" -e "s|value: main|value: $REVISION|" bootstrap.yaml | kubectl apply -f -

for app in open5gs ueransim-gnb monitoring kube-triage; do
  echo "Waiting for $app"
  timeout 600 bash -c "until kubectl -n argocd get application $app >/dev/null 2>&1; do sleep 2; done"
  kubectl -n argocd wait "application/$app" --for=jsonpath='{.status.operationState.phase}'=Succeeded --timeout=5m
done
# An application can look healthy before its pods exist, so check the pods themselves.
kubectl -n core-5g rollout status statefulset/open5gs-mongodb --timeout=5m
for ns in core-5g kube-triage monitoring; do
  kubectl -n "$ns" wait deployment --all --for=condition=Available --timeout=5m
done
for app in open5gs ueransim-gnb monitoring kube-triage; do
  # Argo CD can keep showing an old status for minutes, so ask it to look again.
  for attempt in 1 2 3 4 5 6; do
    kubectl -n argocd annotate application "$app" argocd.argoproj.io/refresh=normal --overwrite >/dev/null
    kubectl -n argocd wait "application/$app" --for=jsonpath='{.status.health.status}'=Healthy --timeout=30s && break
    [[ $attempt -lt 6 ]] || exit 1
  done
done
kubectl -n argocd get applications
