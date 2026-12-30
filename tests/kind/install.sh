#!/usr/bin/env bash
# Builds the images and installs the chart in the local cluster. Running it
# again installs the current state of the source.
. "$(dirname "$0")/env.sh"

make -C ../.. images
load allein:dev allein-web:dev allein-sandbox:dev

# Placeholders until the components use a database, storage and sign-in.
secret() { kubectl create secret generic "$@" -n allein --dry-run=client -o yaml | kubectl apply -f -; }
secret allein-database --from-literal=uri=postgresql://allein@database/allein
secret allein-object-storage --from-literal=accessKeyId=allein --from-literal=secretAccessKey=allein
secret allein-oidc --from-literal=clientSecret=allein

helm upgrade --install allein ../../charts/allein -n allein -f values.yaml --wait --timeout 3m
# The images have the same tag every time, so running pods have to be replaced.
kubectl rollout restart deployment -n allein
kubectl rollout status deployment -n allein --timeout=2m

echo
echo "To open Allein at http://localhost:8080:"
echo "  KUBECONFIG=tests/kind/local/kubeconfig kubectl port-forward -n allein service/allein-web 8080:80"
