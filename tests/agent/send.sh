#!/usr/bin/env bash
# Sends one message to the agent and prints its finished steps, then the token
# usage of every model request. Further messages continue the same conversation.
# Usage: send.sh "message"
. "$(dirname "$0")/../kind/env.sh"
MESSAGE=${1:?Usage: send.sh "message"}
START=$(date -u +%Y-%m-%dT%H:%M:%SZ)
TOKEN=$(kubectl get secret -n allein run-token -o jsonpath='{.data.token}' | base64 -d)
# The token goes through standard input, so it never appears in the pod definition.
printf '%s\n%s' "$TOKEN" "$MESSAGE" | kubectl exec -i -n allein-sandbox sandbox -- /opt/allein/bin/python /app/run.py
echo
kubectl logs -n allein deploy/model-gateway --since-time="$START" | grep '^{'
