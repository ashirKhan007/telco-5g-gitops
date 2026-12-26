#!/usr/bin/env bash
set -uo pipefail
source scripts/lib.sh
fail=0
check() { local want=$1 what=$2; shift 2; if "$@"; then got=yes; else got=no; fi
  if [[ $got == "$want" ]]; then echo "OK    $what: $got"; else echo "WRONG $what: $got, expected $want"; fail=1; fi; }
ue() { timeout 40 kubectl -n "$NS" exec "deployment/$PHONES" -- "$@"; }
get() { ue curl -4 -sf -o /dev/null --noproxy '*' --interface "$1" --max-time 5 "http://$2"; }
PAY=$(kubectl -n $NS get svc payment -o jsonpath='{.spec.clusterIP}'); VID=$(kubectl -n $NS get svc video -o jsonpath='{.spec.clusterIP}')
ip_of() { ue ip -4 -o addr show "$1" | grep -oP 'inet \K[0-9.]+'; }
A=$(ip_of uesimtun0); B=$(ip_of uesimtun1)
echo "phone A=$A (has pack)  phone B=$B (no pack)  payment=$PAY video=$VID"
PID=$(pgrep -f open5gs-upfd | tail -1)
inupf() { sudo nsenter -t "$PID" -n "$@"; }
inupf ip -br addr

check yes "A payment before rules" get uesimtun0 "$PAY/pay"
check yes "B video before rules" get uesimtun1 "$VID/small"

inupf nft -f - <<N
table inet pack {
  set payment { type ipv4_addr; elements = { $PAY } }
  set packs { type ipv4_addr; }
  counter pay_bytes {}
  quota qa { over 5 mbytes }
  quota qb { over 5 mbytes }
  chain gate {
    type filter hook forward priority 0; policy accept;
    ip saddr @packs ip daddr @payment counter name pay_bytes accept
    ip daddr @packs ip saddr @payment counter name pay_bytes accept
    ip saddr $A quota name qa drop
    ip daddr $A quota name qa drop
    ip saddr $B quota name qb drop
    ip daddr $B quota name qb drop
  }
}
N
inupf nft add element inet pack packs "{ $A }"
echo "--- quota 5 MB each. Both start a 50 MB film; A pays all the time"
( for i in $(seq 30); do get uesimtun0 "$PAY/pay" && echo ok || echo bad; sleep 0.3; done > /tmp/pays ) & p=$!
for t in uesimtun0 uesimtun1; do
  ue curl -4 -s -o /dev/null --noproxy '*' --interface $t --max-time 12 -w "$t film stopped after %{size_download} bytes\n" "http://$VID/film"
done
wait $p; echo "A payments during and after cut-off: $(sort /tmp/pays | uniq -c | xargs)"
grep -q bad /tmp/pays && { fail=1; echo "WRONG a payment failed"; }
check no  "A video after quota" get uesimtun0 "$VID/small"
check yes "A payment after quota" get uesimtun0 "$PAY/pay"
check no  "B video after quota" get uesimtun1 "$VID/small"
check no  "B payment after quota, no pack" get uesimtun1 "$PAY/pay"
s=$(date +%s%N); inupf nft add element inet pack packs "{ $B }"; echo "B buys the pack ($(( ($(date +%s%N)-s)/1000000 )) ms to apply)"
check yes "B payment right after buying, same connection" get uesimtun1 "$PAY/pay"
check no  "B video still stopped" get uesimtun1 "$VID/small"
inupf nft reset quota inet pack qa >/dev/null
check yes "A video after a data top-up" get uesimtun0 "$VID/small"
inupf nft list table inet pack
echo "--- who has which address, according to the core"
POD=$(kubectl -n $NS get pods -o name | grep smf | head -1)
kubectl -n $NS exec "$POD" -- open5gs-smfd -v 2>&1 | head -2
kubectl get --raw "/api/v1/namespaces/core-5g/services/open5gs-smf-metrics:9090/proxy/pdu-info" 2>&1 | head -c 1500; echo
exit $fail
