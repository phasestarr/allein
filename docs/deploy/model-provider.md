# Model provider

Allein uses either Vertex AI or the Gemini API. Only the model gateway receives access.

## Vertex AI with Workload Identity Federation

This is the recommended setup. It uses the location `global`, because the default models are not available in every region.

The model gateway proves its identity with a short-lived token from the cluster, and Google exchanges it for short-lived access. There is no key to store, leak or rotate.

The cluster does not have to be reachable from the internet, because its public signing keys are uploaded once. Only the model gateway's service account is accepted.

1. Get the issuer and public keys from the cluster:

   ```sh
   kubectl get --raw /.well-known/openid-configuration | jq -r .issuer
   kubectl get --raw /openid/v1/jwks > cluster-jwks.json
   ```

2. Configure Google Cloud, for example in Cloud Shell:

   ```sh
   PROJECT_ID=<project-id>
   ISSUER=<issuer from step 1>
   PROJECT_NUMBER=$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')
   SUBJECT=system:serviceaccount:allein:allein-model-gateway
   POOL=projects/$PROJECT_NUMBER/locations/global/workloadIdentityPools/allein
   gcloud config set project "$PROJECT_ID"

   gcloud services enable aiplatform.googleapis.com iam.googleapis.com \
     iamcredentials.googleapis.com sts.googleapis.com cloudresourcemanager.googleapis.com

   gcloud iam workload-identity-pools create allein --location=global

   gcloud iam workload-identity-pools providers create-oidc cluster \
     --location=global --workload-identity-pool=allein \
     --issuer-uri="$ISSUER" --jwk-json-path=cluster-jwks.json \
     --attribute-mapping="google.subject=assertion.sub" \
     --attribute-condition="assertion.sub == '$SUBJECT'"

   gcloud projects add-iam-policy-binding "$PROJECT_ID" \
     --role=roles/aiplatform.user --condition=None \
     --member="principal://iam.googleapis.com/$POOL/subject/$SUBJECT"

   echo "$POOL/providers/cluster"
   ```

   `SUBJECT` contains the application namespace and the name of the model gateway's service account. Change it if your namespace or release name is not `allein`.

3. Set `model.vertex.workloadIdentityProvider` to the name that the last command prints. It is not a secret.

From this name, the chart creates everything the model gateway needs: a configuration file for Google's libraries and a service account token that only this provider accepts. No other component receives them.

If the cluster's signing keys change, upload the new ones with `gcloud iam workload-identity-pools providers update-oidc` and `--jwk-json-path`. Until then, model requests fail.

Google's guide to [federation with Kubernetes](https://docs.cloud.google.com/iam/docs/workload-identity-federation-with-kubernetes) has more background. Allein uses direct access, without a Google service account.

## Gemini API

The Gemini API uses an API key, which belongs to a Google Cloud project.

1. Create the key in [Google AI Studio](https://aistudio.google.com/). Its project needs billing, and the Gemini API (`generativelanguage.googleapis.com`) must be enabled.
2. Store the key in a Secret:

   ```sh
   kubectl create secret generic allein-gemini -n allein --from-literal=apiKey=<key>
   ```

3. Set `model.provider` to `gemini` and `model.gemini.existingSecret` to `allein-gemini`.

**Watch the balance.** New billing accounts [pay in advance](https://aistudio.google.com/docs/billing). When the credit is used up, every run fails until more is added. AI Studio can add credit automatically.

| Error in a run | Cause |
|---|---|
| 400, `API_KEY_INVALID` | The key is wrong or was deleted. |
| 402 | The credit is used up. |
| 403, `SERVICE_DISABLED` | The Gemini API is not enabled in the key's project. |

Do not use a project without billing. Under the [Gemini API terms](https://aistudio.google.com/docs/terms), content sent to unpaid services can be used to improve Google's products.
