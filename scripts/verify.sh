#!/usr/bin/env bash
# Checks that both simulated phones register and one reaches the internet through the 5G core.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

# The phones may have started before the subscriber database was ready, so start them fresh.
restart "$PHONES"
wait_online 120 || { echo "The phone has no internet" >&2; kubectl -n "$NS" logs "deployment/$PHONES" --tail=40; exit 1; }
for imsi in 999700000000001 999700000000002; do
  # The internet check covers only the first phone, so give the second one time to register.
  for attempt in $(seq 15); do
    logs=$(kubectl -n "$NS" logs "deployment/$PHONES")
    grep -q "\[$imsi|nas\].*Registration is successful" <<<"$logs" && break
    [[ $attempt -lt 15 ]] || { echo "$imsi did not register" >&2; tail -40 <<<"$logs"; exit 1; }
    sleep 2
  done
  echo "Phone $imsi registered"
done
echo "Internet works through the 5G tunnel"
