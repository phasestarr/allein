# Tests

| Path | Content |
|---|---|
| [canonical/](canonical/README.md) | How the Antigravity SDK and other dependencies really behave |
| [crash-tests.md](crash-tests.md) | Failure tests for the finished app |
| [kind/](kind) | A [local cluster](#local-cluster) with gVisor, and the installation of the chart in it |
| [agent/](agent) | A [single agent](#run-a-single-agent) in that cluster, without the chart |

## Local cluster

It needs an x86-64 machine with Docker, [kind](https://kind.sigs.k8s.io/), kubectl, Helm, make, OpenSSL and Bash. Git Bash on Windows works.

```sh
bash tests/kind/cluster.sh
```

The cluster can then be used in one of two ways, but not both at once. To change from the chart to the single agent, uninstall the chart. For the opposite direction, create a new cluster.

### Install the chart

```sh
bash tests/kind/install.sh
```

This builds the images and installs the chart with [`values.yaml`](kind/values.yaml). Run it again after every change.

### Run a single agent

This starts one sandbox with the settings from [Sandbox](../docs/sandbox.md) and a minimal model gateway that connects to Vertex AI without a stored key. It does not use the chart.

**1. Register the cluster at Google Cloud.** This is needed once. `cluster.sh` has printed the cluster's issuer and written its public keys to `tests/kind/local/cluster-jwks.json`. Follow step 2 of [Workload Identity Federation](../docs/deploy/model-provider.md#vertex-ai-with-workload-identity-federation) with that issuer and key file. Use a separate pool, such as `allein-local`, so that it can be deleted without affecting a real cluster. Then write the configuration for the test gateway:

```sh
gcloud iam workload-identity-pools create-cred-config "$POOL/providers/cluster" \
  --credential-source-file=/var/run/service-account/token --credential-source-type=text \
  --output-file=credential-configuration.json
```

Save the file as `tests/kind/local/credential-configuration.json`.

**2. Start the gateway and a sandbox.**

```sh
bash tests/agent/start.sh <project-id>
```

The first start builds the sandbox image, which takes a few minutes and 3 GB. The last lines confirm that the sandbox runs on gVisor, reaches the gateway and cannot reach the internet. Running the script again starts with an empty sandbox.

**3. Send messages.**

```sh
bash tests/agent/send.sh "Make a small Excel file with sample sales data and a chart."
```

This prints each finished step, then the token usage of every model request. Another message continues the same conversation. Files stay in the sandbox under `/workspace`. Requests use the real model and are billed to the project.

### Delete the cluster

```sh
kind delete cluster --name allein-local
```

### Notes

- `tests/kind/local/` is not in Git. Keep `sa.key` private: whoever has it can sign tokens that the Google pool accepts.
- To use kubectl, set `KUBECONFIG` to `tests/kind/local/kubeconfig`. The scripts do not touch your own configuration.
- The signing key is reused when the cluster is created again, so it does not have to be registered again.
- `cluster.sh` uses gVisor's default platform, and falls back to `ptrace` where that [cannot start](canonical/sandbox.md#gvisor).
