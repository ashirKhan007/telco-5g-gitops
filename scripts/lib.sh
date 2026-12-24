# shellcheck shell=bash
NS=core-5g
PHONES=deployment/ueransim-gnb-ues

# Sends a web request through the 5G tunnel of the first phone, not through the pod's normal network.
phone_online() {
  timeout 8 kubectl -n "$NS" exec "$PHONES" -- \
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
