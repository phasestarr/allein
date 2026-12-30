# Shared settings. Sourced by the other scripts.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
CLUSTER=allein-local
LOCAL="$(mkdir -p local && cd local && (pwd -W 2>/dev/null || pwd))"
export KUBECONFIG="$LOCAL/kubeconfig"
export MSYS_NO_PATHCONV=1 # Git Bash on Windows must not rewrite container paths

# Without this, every build gets a new ID, even if nothing changed.
export BUILDX_NO_DEFAULT_ATTESTATIONS=1

# Copies images into the cluster, but only those that changed: the sandbox image
# has 3 GB, and kind would copy it every time.
load() {
  local image id node=$CLUSTER-control-plane
  for image; do
    id=$(docker image inspect -f '{{.Id}}' "$image")
    [ "$(docker exec $node cat "/var/loaded-${image%:*}" 2>/dev/null)" = "$id" ] && continue
    kind load docker-image "$image" --name $CLUSTER
    docker exec $node sh -c "echo $id > /var/loaded-${image%:*}"
  done
}
