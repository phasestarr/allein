#!/usr/bin/env bash
# Creates a local kind cluster with gVisor.
. "$(dirname "$0")/env.sh"

# The signing key for service account tokens is kept, so a recreated cluster
# still matches its registration at Google.
if [ ! -f local/sa.key ]; then
  openssl genrsa -out local/sa.key 2048
  openssl rsa -in local/sa.key -pubout -out local/sa.pub
fi

docker build -q -t allein-local-node -f node.Dockerfile .

# gVisor's default platform cannot start where every process already has a seccomp
# notify listener, which is the case under WSL 2 with networkingMode=mirrored.
PLATFORM=systrap
docker run --rm --privileged --entrypoint runsc allein-local-node \
  --network=none --platform=systrap do true >/dev/null 2>&1 || PLATFORM=ptrace
printf '[runsc_config]\n  platform = "%s"\n' "$PLATFORM" > local/runsc.toml

cat > local/kind.yaml <<YAML
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: $CLUSTER
nodes:
- role: control-plane
  image: allein-local-node
  extraMounts:
  - {hostPath: "$LOCAL/sa.key", containerPath: /etc/kubernetes/pki/sa.key, readOnly: true}
  - {hostPath: "$LOCAL/sa.pub", containerPath: /etc/kubernetes/pki/sa.pub, readOnly: true}
  - {hostPath: "$LOCAL/runsc.toml", containerPath: /etc/containerd/runsc.toml, readOnly: true}
containerdConfigPatches:
- |-
  [plugins."io.containerd.cri.v1.runtime".containerd.runtimes.runsc]
    runtime_type = "io.containerd.runsc.v1"
  [plugins."io.containerd.cri.v1.runtime".containerd.runtimes.runsc.options]
    TypeUrl = "io.containerd.runsc.v1.options"
    ConfigPath = "/etc/containerd/runsc.toml"
YAML
kind create cluster --config local/kind.yaml --wait 90s
kubectl apply -f cluster.yaml
kubectl get --raw /openid/v1/jwks > local/cluster-jwks.json

echo
echo "gVisor platform: $PLATFORM"
echo "Issuer:          $(kubectl get --raw /.well-known/openid-configuration | sed 's/.*"issuer":"\([^"]*\)".*/\1/')"
echo "Public keys:     tests/kind/local/cluster-jwks.json"
