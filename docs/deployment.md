# Deployment

Allein is installed with a Helm chart and is designed for Argo CD. The chart installs Allein only. It does not create a database, a bucket or an identity provider, and it never asks for administrator access to them.

This page describes how the chart behaves. The instructions for operators are in the [operator guide](deploy/README.md).

## Responsibilities

| The cluster operator provides | The Allein chart provides |
|---|---|
| PostgreSQL database and user | Schema migrations |
| S3-compatible bucket and credentials | Application Deployments and Services |
| OIDC application registration and its client secret | Sandbox namespace with its permissions, network policies and quota |
| Vertex AI access or a Gemini API key | Checks before and after the app starts |
| gVisor on the nodes and its `RuntimeClass` | Default sandbox image |
| A network plugin that enforces `NetworkPolicy` | Example manifests for common setups |
| Ingress controller, TLS certificate and DNS name | Ingress or HTTPRoute for the web app, if wanted |
| The application namespace and its Secrets | |

Operators normally manage these resources in their own Argo CD Application, separate from Allein. This keeps the database safe when Allein is removed or reinstalled, and Allein works the same with a managed service, CloudNativePG or a plain PostgreSQL server.

## Stages

| Stage | Done by | What happens |
|---|---|---|
| 1. Prerequisites | Operator | Everything in the left column above exists. |
| 2. Settings | Operator | Helm values and an Argo CD Application are written, usually in a separate Git repository. |
| 3. Base resources | Chart | Sandbox namespace, service accounts, permissions, network policies and settings are created. |
| 4. Checks and migrations | Chart, as Jobs | One Job confirms that gVisor works, another updates the database schema. If one fails, the installation stops here. |
| 5. Application | Chart | The components start. Each is ready only when the schema is new enough. |
| 6. Isolation test | Provisioner | A test sandbox confirms the network isolation. Only then can runs start. |

An upgrade changes the chart version and goes through the same stages from the third one. If it stops, the previous version keeps running.

Stages 3 to 5 are Argo CD [sync waves](https://argo-cd.readthedocs.io/en/stable/user-guide/sync-waves/). Plain Helm creates everything at once. This is safe too, because the components wait for the schema and the provisioner refuses runs until its test succeeds. Helm reports a failed Job only with [the options in the operator guide](deploy/README.md#3-install-and-upgrade).

## Namespaces

| Namespace | Created by | Reason |
|---|---|---|
| Application, such as `allein` | Operator | Its Secrets must exist before the chart is installed. |
| Sandboxes, such as `allein-sandbox` | Chart | It belongs to Allein alone and contains nothing the operator has to prepare. |

Operators who manage all namespaces themselves can turn off its creation. Allein never creates a namespace while it runs, because that would need permissions for the whole cluster.

## Migrations

Migrations run in an ordinary Kubernetes Job. It is in an earlier Argo CD sync wave than the application.

It is not an Argo CD hook. Hooks [do not run during a selective sync](https://argo-cd.readthedocs.io/en/stable/user-guide/selective_sync/), and a `PreSync` hook runs before the chart's own ConfigMap and service account exist.

The Job's name contains a hash of its definition, which includes the release version. Kubernetes does not allow a Job to be changed, so without the hash, a new release or a new setting would make the sync fail. The gVisor check is named in the same way.

These rules make upgrades safe however the chart is applied:

- Each component checks the schema version when it starts and is not ready until the schema is new enough.
- If a migration fails, Argo CD stops there and the previous version keeps running. To try the same version again, delete the failed Job and sync.
- Migrations stay compatible with the previous release, so old and new pods can run together during an update. A column is removed only in a later release than the one that stops using it.

The Job must not set `ttlSecondsAfterFinished`. If Kubernetes deleted it, Argo CD would see it as missing and run it again. Migrations are safe to repeat regardless.

## Preflight checks

gVisor is required, and there is no fallback. It is checked twice, because a cluster can also change later.

**During installation,** a Job starts in the sandbox namespace with the same `RuntimeClass` as a sandbox and confirms that it really runs on gVisor. It needs no Kubernetes permissions. If the `RuntimeClass` is missing or does not work, the Job reaches its time limit and Argo CD stops before the application starts.

**While the app runs,** the provisioner starts a test sandbox before it allows any run, and confirms that:

- the pod really runs on gVisor;
- the pod can reach the model gateway;
- the pod cannot reach the internet, the Kubernetes API or cluster DNS;
- the provisioner cannot connect to the pod, because only the worker may.

If this check fails, the app still starts and existing threads can be read, but new runs are refused with a clear reason.

## Argo CD notes

- Sandbox pods are created while the app runs and are not part of the Application. They must not carry Argo CD tracking labels or annotations, or Argo CD could delete them.
- The chart does not generate random secrets, because Argo CD renders the chart repeatedly and would produce a new value each time.
