# Allein

Allein is a self-hosted web platform for running [Google Antigravity](https://antigravity.google/docs/sdk/) agents on your own Kubernetes cluster. People use it from a browser, much like the Antigravity client, while all the work happens on the server. Closing the tab does not stop a task.

- **Native agent behavior.** The Antigravity harness runs unmodified, with its own shell and file tools.
- **Isolated by default.** Each conversation works in its own gVisor sandbox, with no internet access and no real credentials inside.
- **Cluster-neutral.** Bring any PostgreSQL database, S3-compatible bucket and OIDC provider. Allein does not install them for you.
- **GitOps-friendly.** Ships as a Helm chart designed for Argo CD.

> **Status:** design stage. The images and the chart can be installed, but the components only answer health checks so far. The Antigravity SDK is itself an alpha release.

## Documentation

Start with the first three if you are new to the project.

| Document | What it covers |
|---|---|
| [Product](docs/product.md) | Purpose, principles, and v1 scope |
| [Domain model](docs/domain-model.md) | Vocabulary, invariants, and states |
| [Architecture](docs/architecture.md) | Components, trust boundaries, and the model gateway |
| [Data model](docs/data-model.md) | Database tables, and what deleting removes and keeps |
| [Sandbox](docs/sandbox.md) | The pod where the agent runs, its tools, and its network |
| [Run lifecycle](docs/run-lifecycle.md) | Starting, saving, restoring, and failure handling |
| [User interface](docs/user-interface.md) | Layout, message bubbles, and agent events |
| [Files](docs/files.md) | Uploads, downloads, files in answers, and the file gateway |
| [Authentication](docs/authentication.md) | Sign-in, login sessions, and user identity |
| [Limits](docs/limits.md) | Concurrency, usage, and storage limits |
| [Deployment](docs/deployment.md) | What the operator provides, what the chart does, and in which order |
| [Observability and administration](docs/observability-and-administration.md) | Telemetry, and managing limits and users |
| [Operator guide](docs/deploy/README.md) | Preparing a cluster, settings, installation |
| [Tests](tests/README.md) | Verified behavior of the SDK and other dependencies, a local test cluster, and planned crash tests |

## Repository

| Path | Content |
|---|---|
| `cmd/allein/` | Go program with all server components. Each one runs it in a different role. |
| `web/` | Web app, with its own image |
| `sandbox/` | Sandbox image: the agent's software and the sandbox runtime |
| `charts/allein/` | Helm chart. [`values.yaml`](charts/allein/values.yaml) lists every setting. |
| `docs/` | Design, and the operator guide in `docs/deploy/` |
| `tests/` | Verified behavior, local cluster |
| `.github/workflows/` | [Checks and releases](#checks-and-releases) |

`make check` runs the same checks as CI, and `make images` builds the images. Both need Docker, Helm, uv and make. [Local cluster](tests/README.md#local-cluster) shows how to install the chart on your own machine.

### Checks and releases

| Workflow | Started by | Result |
|---|---|---|
| CI | Every pull request | Checks the code, new dependencies and image builds. `main` accepts only pull requests that pass. |
| Publish | Every merge into `main` | A preview version of the images and the chart, such as `0.0.0-main.42` |
| Release | By hand: **Actions › Release › Run workflow** | The version entered there, such as `1.2.3`, with a Git tag and release notes |

## License

[Apache License 2.0](LICENSE)
