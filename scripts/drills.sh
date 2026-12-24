#!/usr/bin/env bash
# Breaks the platform on purpose and measures what happens.
# Usage: drills.sh upf|amf|smf|drift|triage. CI runs each one in its own cluster, in parallel.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
OUT=${OUT:-results.md}

restart_phones() { kubectl -n "$NS" rollout restart "$PHONES" >/dev/null; kubectl -n "$NS" rollout status "$PHONES" --timeout=2m >/dev/null; }
restart_radio() {
  kubectl -n "$NS" rollout restart deployment/ueransim-gnb >/dev/null
  kubectl -n "$NS" rollout status deployment/ueransim-gnb --timeout=2m >/dev/null
  restart_phones
}

# drill NAME DEPLOYMENT COMMAND...
drill() {
  local name=$1 target=$2; shift 2
  wait_online 120 || { restart_radio; wait_online 180; }
  echo "== $name"
  local start=$SECONDS down="" up="" ready="" calm=$SECONDS
  "$@" >/dev/null
  # Watch the connected phone for up to 2 minutes. Stop early once the component is ready
  # and the phone has then been online for 30 seconds without a break.
  while ((SECONDS - start < 120)); do
    if phone_online; then
      [[ -n $down && -z $up ]] && up=$((SECONDS - start))
    else
      [[ -z $down ]] && down=$((SECONDS - start))
      up=""
      calm=$SECONDS
    fi
    if [[ -z $ready && $((SECONDS - start)) -gt 3 ]] && kubectl -n "$NS" rollout status "deployment/$target" --timeout=1s >/dev/null 2>&1; then
      ready=$((SECONDS - start))
      calm=$SECONDS
    fi
    [[ -n $ready ]] && ((SECONDS - calm >= 30)) && break
    sleep 1
  done
  local traffic
  if [[ -z $down ]]; then traffic="no interruption"
  elif [[ -n $up ]]; then traffic="back after ${up}s"
  else traffic="did not return in 120s"; fi

  local fresh="yes"
  restart_phones
  wait_online 90 || { fresh="only after the radio tower restarts"; restart_radio; wait_online 180 || fresh="no"; }
  echo "| $name | ${ready:-over 120}s | $traffic | $fresh |" | tee -a "$OUT"
}

kill_pod() {
  local labels
  labels=$(kubectl -n "$NS" get deployment "$1" -o json | jq -r '.spec.selector.matchLabels | to_entries | map("\(.key)=\(.value)") | join(",")')
  kubectl -n "$NS" delete pod -l "$labels" --wait=false
}

# A pod with a wrong image should raise an alert and reach kube-triage with no human action.
triage_drill() {
  echo "== Broken release"
  local start=$SECONDS line=""
  kubectl -n "$NS" run amf-canary --image=docker.io/gradiant/open5gs:does-not-exist --restart=Never >/dev/null
  while ((SECONDS - start < 420)); do
    line=$(kubectl -n kube-triage logs deployment/kube-triage --tail=-1 | grep 'diagnosis.*amf-canary' | tail -1 || true)
    [[ -n $line ]] && break
    sleep 3
  done
  kubectl -n "$NS" delete pod amf-canary --wait=false >/dev/null
  [[ -n $line ]] || { echo "No diagnosis arrived" >&2; return 1; }
  local summary
  summary=$(jq -r '.findings[0].summary' <<<"${line#*diagnosis }")
  printf 'A release with a wrong image was diagnosed %ss after it was created, with no human action: "%s"\n' "$((SECONDS - start))" "$summary" | tee -a "$OUT"
}

case "${1:-}" in
  upf) drill "UPF pod killed (user traffic)" open5gs-upf kill_pod open5gs-upf ;;
  amf) drill "AMF pod killed (registration)" open5gs-amf kill_pod open5gs-amf ;;
  smf) drill "SMF pod killed (sessions)" open5gs-smf kill_pod open5gs-smf ;;
  drift) drill "AMF scaled to zero by hand" open5gs-amf kubectl -n "$NS" scale deployment/open5gs-amf --replicas=0 ;;
  triage) triage_drill ;;
  *) echo "Usage: drills.sh upf|amf|smf|drift|triage" >&2; exit 2 ;;
esac
