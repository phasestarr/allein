# Operator guide

How to prepare a cluster for Allein and install it. [Deployment](../deployment.md) explains what the chart does at each stage.

> Allein has not been released yet. Names and values on these pages can still change.

## 1. Prerequisites

Everything here has to exist before the installation. Decide three names first, because they are registered with other services:

| Name | Registered at |
|---|---|
| Public address, such as `https://allein.example.com` | DNS and the OIDC provider |
| Application namespace, such as `allein` | Google Cloud, with Vertex AI |
| Release name, `allein` | Google Cloud, with Vertex AI |

| Requirement | Details |
|---|---|
| Kubernetes 1.29 or later, with amd64 nodes | The images are not built for arm64. |
| gVisor on the nodes that run sandboxes, and a `RuntimeClass` for it | [gVisor installation](https://gvisor.dev/docs/user_guide/install/) |
| A network plugin that enforces `NetworkPolicy` | |
| PostgreSQL database and S3-compatible bucket | [Database and storage](storage.md) |
| Vertex AI access or a Gemini API key | [Model provider](model-provider.md) |
| OIDC application registration | [Identity provider](identity-provider.md) |
| Ingress controller, DNS name and TLS certificate | [Access from outside](#access-from-outside) |
| The application namespace with its Secrets | [Settings and Secrets](#2-settings-and-secrets) |

The nodes need room for the [concurrency limits](../limits.md#concurrency): up to 40 sandboxes, each with at most 1 CPU core, 2 GiB of memory and 5 GiB of temporary disk by default. Sandboxes reserve less than that, so give them nodes of their own if other apps must not be affected. `sandbox.nodeSelector` and `sandbox.tolerations` select the nodes.

With Cilium as a replacement for kube-proxy, set its option [`socketLB.hostNamespaceOnly`](https://docs.cilium.io/en/stable/network/kubernetes/kubeproxy-free/#socket-loadbalancer-bypass-in-pod-namespace). Pods on gVisor cannot reach Services without it.

### Access from outside

Allein needs one hostname, and it must use HTTPS. Browsers refuse Allein's [login cookie](../authentication.md#login-session) without it.

```mermaid
flowchart LR
  browser([Browser]) -- HTTPS --> controller[Ingress controller] -- HTTP --> web[Service allein-web]
```

1. **Ingress controller.** One controller usually serves all apps of a cluster. A Gateway API implementation works as well.
2. **DNS.** The hostname points to the address of the controller.
3. **TLS certificate.** Store it as a Secret in the application namespace, or let a tool such as cert-manager create it.
4. **Ingress.** It connects the hostname and certificate to the Service `allein-web`, which is the only one that needs to be reachable. The chart creates it if `ingress.enabled` or `httpRoute.enabled` is set. Otherwise, create your own.
5. **Public address.** Set `publicUrl` to the same address, and register `<publicUrl>/api/auth/callback` as the redirect URI at the OIDC provider. Allein cannot find out its own address, because it only sees requests from inside the cluster.

The controller must:

- accept request bodies of at least the [file size limit](../limits.md#files-and-messages), which is 100 MiB by default;
- allow several minutes for reading one request, because a large upload over a slow connection takes that long;
- pass responses on without collecting them first, because progress is streamed;
- keep a response open as long as something arrives every 15 seconds.

## 2. Settings and Secrets

Settings go into Helm values. Credentials never do: create Secrets in the application namespace and enter their names.

| Secret for | Default keys |
|---|---|
| Database | `uri` |
| Object storage | `accessKeyId`, `secretAccessKey` |
| OIDC | `clientSecret` |
| Gemini API, if used | `apiKey` |

The keys can be changed to match Secrets that already exist. A typical `values.yaml`:

```yaml
publicUrl: https://allein.example.com

ingress:                    # or httpRoute, for the Gateway API
  enabled: true
  className: <class-name>
  tlsSecret: allein-tls

database:
  existingSecret: allein-database

objectStorage:
  endpoint: https://s3.example.com
  bucket: allein
  existingSecret: allein-object-storage

oidc:
  provider: entra           # or oidc, for any other provider
  issuer: https://login.microsoftonline.com/<tenant-id>/v2.0
  clientId: <client-id>
  existingSecret: allein-oidc

model:
  provider: vertex          # or gemini
  vertex:
    project: <project-id>
    workloadIdentityProvider: projects/<project-number>/locations/global/workloadIdentityPools/allein/providers/cluster

limits:
  app:
    storedBytes: 460800Mi   # 450 GiB, somewhat below the bucket's real capacity
```

The chart's [`values.yaml`](../../charts/allein/values.yaml) lists every setting with its default. Missing or misspelled settings are reported before anything is installed.

Components read their Secrets when they start. After changing one, restart them with `kubectl rollout restart deployment -n allein`.

Any method that creates Secrets in the cluster works, such as External Secrets Operator or Sealed Secrets. Argo CD [recommends this approach](https://argo-cd.readthedocs.io/en/stable/operator-manual/secret-management/) over adding secrets while manifests are generated.

### Your own sandbox namespace

The chart creates the namespace for sandboxes, called `allein-sandbox` if the application namespace is `allein`. Create it yourself if your cluster requires that, or if the images come from a registry that needs a password: the pull Secret must exist in both namespaces before the installation.

```sh
kubectl create namespace allein-sandbox
kubectl label namespace allein-sandbox pod-security.kubernetes.io/enforce=restricted
```

Then set `sandbox.createNamespace` to `false`. Nothing else may run in this namespace.

## 3. Install and upgrade

The chart is an OCI artifact and can be installed with Helm:

```sh
helm upgrade --install allein oci://ghcr.io/phasestarr/charts/allein --version <version> \
  -n allein -f values.yaml --wait --wait-for-jobs --timeout 10m
```

The same command upgrades. Keep both `--wait` options: without them, Helm reports success even if gVisor is missing or the migration fails.

With Argo CD, the same installation is an Application:

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: allein
  namespace: argocd
spec:
  project: default          # must allow both namespaces, and creating a Namespace
  source:
    repoURL: ghcr.io/phasestarr/charts
    chart: allein
    targetRevision: <version>
    helm:
      valuesObject: {}      # the content of values.yaml
  destination:
    server: https://kubernetes.default.svc
    namespace: allein
  syncPolicy:
    automated: {prune: true}
```

To upgrade, change the version. Keep the release name `allein`, because the names of the Services and of the identity that Google accepts are derived from it.

| If this happens | Look at |
|---|---|
| The sync or Helm stops at the gVisor check | The Job in the sandbox namespace. Its events name the cause, usually that gVisor or its `RuntimeClass` is missing. After fixing it, delete the Job, then sync or run Helm again. |
| The sync or Helm stops at the migration | The log of the migration Job in the application namespace |
| The app runs but refuses new runs | The reason shown in the app, and the provisioner's log |
