#!/usr/bin/env bash
# Test 6: cut the cluster node off from the internet, then deploy.
# The good package should deploy fine. The tampered ones should be refused
# before anything touches the cluster.
#
# Needs: a kind cluster called zarf-lab with `zarf init` already done
# (see README), and tests 3 + 4 run first.
cd "$(dirname "$0")/.." && source scripts/common.sh

NODE=zarf-lab-control-plane

airgap_on() {
  # allow private ranges + localhost, drop everything else (IPv4 and IPv6!)
  docker exec $NODE sh -c "iptables -I OUTPUT -d 0.0.0.0/0 -j DROP; \
    iptables -I OUTPUT -d 10.0.0.0/8 -j ACCEPT; \
    iptables -I OUTPUT -d 172.16.0.0/12 -j ACCEPT; \
    iptables -I OUTPUT -d 192.168.0.0/16 -j ACCEPT; \
    iptables -I OUTPUT -d 127.0.0.0/8 -j ACCEPT"
  docker exec $NODE ip6tables -I OUTPUT -d 2000::/3 -j DROP
}
airgap_off() {
  docker exec $NODE sh -c "iptables -F OUTPUT"
  docker exec $NODE ip6tables -F OUTPUT
}
trap airgap_off EXIT

airgap_on
echo "--- can the node reach the internet? ---"
docker exec $NODE sh -c "curl -sS -m 8 -o /dev/null https://ghcr.io/v2/ && echo 'YES (airgap not working!)' || echo 'NO - blocked'"
echo

echo "--- 6a: deploy the good package ---"
run "$ZARF" package deploy "$PKG" --key "$GOOD_KEY" --confirm

echo "--- what did the Scorecard job run? ---"
kubectl -n scorecard wait --for=condition=complete job/scorecard-version --timeout=120s >/dev/null
echo "image in the package:  ghcr.io/ossf/scorecard:v5.7.0@sha256:70b1..."
echo "image the pod used:    $(kubectl -n scorecard get pods -l job-name=scorecard-version -o jsonpath='{.items[0].spec.containers[0].image}')"
echo "pull secret added:     $(kubectl -n scorecard get pods -l job-name=scorecard-version -o jsonpath='{.items[0].spec.imagePullSecrets[0].name}')"
echo "job output:"
kubectl -n scorecard logs job/scorecard-version | head -8
echo

echo "--- 6b: deploy the one-byte package (test 3) ---"
run "$ZARF" package deploy out/t3-one-byte.tar.zst --key "$GOOD_KEY" --confirm

echo "--- 6c: deploy the fixed-checksums package (test 4) ---"
run "$ZARF" package deploy out/t4-fixed-checksums.tar.zst --key "$GOOD_KEY" --confirm
