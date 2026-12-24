# shellcheck shell=bash
NS=core-5g
PHONES=ueransim-gnb-ues

# Sends a web request through the 5G tunnel of the first phone, not through the pod's normal network.
phone_online() {
  timeout 8 kubectl -n "$NS" exec "deployment/$PHONES" -- \
    curl -4 -sf -o /dev/null --noproxy '*' --interface uesimtun0 --max-time 4 http://example.com 2>/dev/null
}

# wait_online SECONDS
wait_online() {
  local end=$((SECONDS + $1))
  until phone_online; do
    ((SECONDS < end)) || return 1
    sleep 1
  done
}

# Names of the pods a deployment currently has, one per line.
pods_of() {
  local labels
  labels=$(kubectl -n "$NS" get deployment "$1" -o json | jq -r '.spec.selector.matchLabels | to_entries | map("\(.key)=\(.value)") | join(",")')
  kubectl -n "$NS" get pods -l "$labels" -o name
}

# restart DEPLOYMENT: also waits for the old pods to be gone. Until then, kubectl exec and
# kubectl logs on the deployment can pick an old pod that is shutting down.
restart() {
  local old
  old=$(pods_of "$1")
  kubectl -n "$NS" rollout restart "deployment/$1" >/dev/null
  kubectl -n "$NS" rollout status "deployment/$1" --timeout=2m >/dev/null
  # shellcheck disable=SC2086  # one argument per pod
  [[ -z $old ]] || kubectl -n "$NS" wait --for=delete $old --timeout=90s >/dev/null
}
