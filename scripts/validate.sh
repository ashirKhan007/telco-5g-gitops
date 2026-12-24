#!/usr/bin/env bash
# Fast checks that run before any cluster is created. Needs helm, docker and shellcheck.
set -euo pipefail
cd "$(dirname "$0")/.."
shellcheck -x -e SC1091,SC2034 scripts/*.sh
version() { sed -n "s/^  $1: //p" apps/values.yaml; }
out=$(mktemp -d)
helm lint apps
helm template apps apps > "$out/apps.yaml"
helm template open5gs oci://registry-1.docker.io/gradiantcharts/open5gs --version "$(version open5gs)" -f values/open5gs.yaml > "$out/open5gs.yaml"
helm template ueransim-gnb oci://registry-1.docker.io/gradiantcharts/ueransim-gnb --version "$(version ueransim)" -f values/ueransim.yaml > "$out/ueransim.yaml"
helm template monitoring kube-prometheus-stack --repo https://prometheus-community.github.io/helm-charts --version "$(version prometheusStack)" -f values/monitoring.yaml > "$out/monitoring.yaml"
cp observability/*.yaml "$out/"
chmod -R a+rX "$out"
docker run --rm -v "$out:/m:ro" ghcr.io/yannh/kubeconform:v0.7.0 -summary -ignore-missing-schemas /m
