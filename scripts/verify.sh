#!/usr/bin/env bash
# Checks that both simulated phones register and one reaches the internet through the 5G core.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

# The phones may have started before the subscriber database was ready, so start them fresh.
kubectl -n "$NS" rollout restart "$PHONES"
kubectl -n "$NS" rollout status "$PHONES" --timeout=2m
wait_online 120 || { echo "The phone has no internet" >&2; kubectl -n "$NS" logs "$PHONES" --tail=40; exit 1; }
logs=$(kubectl -n "$NS" logs "$PHONES")
for imsi in 999700000000001 999700000000002; do
  grep -q "\[$imsi|nas\].*Registration is successful" <<<"$logs" || { echo "$imsi did not register" >&2; exit 1; }
  echo "Phone $imsi registered"
done
echo "Internet works through the 5G tunnel"
