#!/usr/bin/env bash
# Test 7: what happens WITHOUT Zarf (or any verification).
# Someone with access to the node points the tag ghcr.io/ossf/scorecard:v5.7.0
# at the alpine image. Kubernetes still shows "ghcr.io/ossf/scorecard:v5.7.0",
# but the container is alpine. Nobody checks.
#
# Uses a namespace labelled zarf.dev/agent=ignore so Zarf's agent leaves
# it alone (otherwise Zarf rewrites the image to its own registry).
cd "$(dirname "$0")/.." && source scripts/common.sh

NODE=zarf-lab-control-plane
NS=tamper-demo

# get both images onto the node (needs internet), keep a backup of the real one
docker exec $NODE crictl pull ghcr.io/ossf/scorecard:v5.7.0 >/dev/null
docker exec $NODE crictl pull docker.io/library/alpine:3.19 >/dev/null
docker exec $NODE ctr -n k8s.io images tag ghcr.io/ossf/scorecard:v5.7.0 ghcr.io/ossf/scorecard:v5.7.0-backup 2>/dev/null

echo "--- re-point the scorecard tag at alpine ---"
docker exec $NODE ctr -n k8s.io images tag --force docker.io/library/alpine:3.19 ghcr.io/ossf/scorecard:v5.7.0
docker exec $NODE crictl images | grep -E "scorecard|alpine"
echo

kubectl create ns $NS >/dev/null 2>&1
kubectl label ns $NS zarf.dev/agent=ignore --overwrite >/dev/null
kubectl -n $NS delete pod trusted-scorecard --ignore-not-found >/dev/null
kubectl -n $NS run trusted-scorecard --image=ghcr.io/ossf/scorecard:v5.7.0 \
  --image-pull-policy=Never --restart=Never --command -- \
  sh -c 'echo "--- inside the container ---"; head -3 /etc/os-release; ls /scorecard 2>/dev/null || echo "/scorecard: not found"'
kubectl -n $NS wait --for=jsonpath='{.status.phase}'=Succeeded pod/trusted-scorecard --timeout=60s >/dev/null

echo "--- what Kubernetes says ---"
kubectl -n $NS get pod trusted-scorecard -o jsonpath='image:   {.spec.containers[0].image}{"\n"}imageID: {.status.containerStatuses[0].imageID}{"\n"}'
echo
echo "--- what actually ran ---"
kubectl -n $NS logs trusted-scorecard

# put the real scorecard back:
# docker exec $NODE ctr -n k8s.io images tag --force ghcr.io/ossf/scorecard:v5.7.0-backup ghcr.io/ossf/scorecard:v5.7.0

echo
echo "--- same thing, but the pod asks for the image by DIGEST ---"
DIGEST=sha256:70b14bcf41b0a1dda48742257a95bf284f81a6dca866e5c96e3f533bb102666f
kubectl -n $NS delete pod pinned-scorecard --ignore-not-found >/dev/null
kubectl -n $NS run pinned-scorecard --image=ghcr.io/ossf/scorecard:v5.7.0@$DIGEST \
  --image-pull-policy=Never --restart=Never -- version
sleep 15
kubectl -n $NS get pod pinned-scorecard -o jsonpath='status: {.status.phase} {.status.containerStatuses[0].state.waiting.reason}{"\n"}'
echo "(the swapped tag is not used - the pod does not start instead of running alpine)"
