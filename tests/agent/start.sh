#!/usr/bin/env bash
# Starts the model gateway and one sandbox in the local cluster.
# Usage: start.sh PROJECT_ID [LOCATION]
. "$(dirname "$0")/../kind/env.sh"
cd ../agent
export PROJECT_ID=${1:?Usage: start.sh PROJECT_ID [LOCATION]} LOCATION=${2:-global}
CONFIG="$LOCAL/credential-configuration.json"
if helm status allein -n allein >/dev/null 2>&1; then echo "Uninstall the chart first: helm uninstall allein -n allein"; exit 1; fi
[ -f "$CONFIG" ] || { echo "Missing $CONFIG. See tests/README.md."; exit 1; }
AUDIENCE="https:$(sed -n 's/.*"audience": *"\([^"]*\)".*/\1/p' "$CONFIG" | head -1)"

docker build -q -t allein-local-gateway gateway
docker build -q -t allein-sandbox:dev ../../sandbox
docker build -q -t allein-local-sandbox sandbox
load allein-local-gateway:latest allein-local-sandbox:latest

kubectl apply -f manifests/base.yaml
kubectl create configmap google-credentials -n allein --from-file="$CONFIG" --dry-run=client -o yaml | kubectl apply -f -
kubectl create secret generic run-token -n allein --from-literal=token="$(openssl rand -hex 24)" --dry-run=client -o yaml | kubectl apply -f -
sed "s|\${PROJECT_ID}|$PROJECT_ID|; s|\${LOCATION}|$LOCATION|; s|\${AUDIENCE}|$AUDIENCE|" manifests/gateway.yaml | kubectl apply -f -
kubectl rollout restart -n allein deploy/model-gateway
kubectl rollout status -n allein deploy/model-gateway --timeout=60s

GATEWAY_IP=$(kubectl get service -n allein model-gateway -o jsonpath='{.spec.clusterIP}')
kubectl delete pod -n allein-sandbox sandbox --ignore-not-found
sed "s|\${PROJECT_ID}|$PROJECT_ID|; s|\${LOCATION}|$LOCATION|; s|\${GATEWAY_IP}|$GATEWAY_IP|" manifests/sandbox.yaml | kubectl apply -f -
kubectl wait -n allein-sandbox --for=condition=Ready pod/sandbox --timeout=90s

echo
kubectl exec -n allein-sandbox sandbox -- python -c '
import socket
def reach(host, port):
    try: socket.create_connection((host, port), 4).close(); return "reachable"
    except OSError: return "blocked"
print("gVisor:       ", "yes" if "gvisor" in open("/proc/version").read().lower() else "NO")
print("Model gateway:", reach("model-gateway", 8080))
print("Internet:     ", reach("1.1.1.1", 443))'
