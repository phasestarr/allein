# Verified behavior

The design depends on software that Allein does not control, mainly the Antigravity SDK. These pages record how it really behaves. The [design documents](../../README.md#documentation) say what Allein does about it.

| Document | Content |
|---|---|
| [Harness](harness.md) | Configuration, agent behavior, tools, background commands, errors, saved state |
| [Events](events.md) | Every event the SDK sends, with its pitfalls |
| [Models and usage](models-and-usage.md) | Default models, thinking, images, token counting |
| [Sandbox](sandbox.md) | gVisor, isolation, speed, memory and disk |
| [Gateway and identity](gateway-and-identity.md) | Model gateway, network behavior, Gemini API, Workload Identity Federation, sign-in |
| [Infrastructure](infrastructure.md) | VersityGW, Argo CD, Kubernetes and PostgreSQL |

## Test setup

| Part | Version |
|---|---|
| Date | 2026-12-29 and 2026-12-30 |
| Antigravity SDK | 0.1.24 (0.1.23 for the upgrade test) |
| Models | `gemini-4-hydrogen` and `gemini-3.1-flash-lite-image` on Vertex AI, location `global`. The main functions were repeated with the Gemini API. |
| Cluster | kind, Kubernetes 1.36.4 |
| gVisor | release-20261228.0, `ptrace` platform |
| VersityGW | 1.12.0 |
| Argo CD | 3.6.7 |

Provider errors and other rare cases were produced by a stand-in for the provider that returned scripted answers. Everything else about the model used the real one, through a gateway and inside gVisor. The [single agent](../README.md#run-a-single-agent) in the local cluster has the same setup.

The SDK is an alpha release. Repeat these tests before changing its version.

## Not verified

| Item | When |
|---|---|
| Losing pods, nodes and services | [Crash tests](../crash-tests.md), after the app exists |
| What the real model deletes in a [cleanup run](../../docs/run-lifecycle.md#cleaning-up-the-workspace) | When the app can run agents |
| Protection against full volumes with the real harness. So far, a small script and a volume of 300 MiB were used. | When the app can run agents |
| Speed with gVisor's default platform. The test PC supported only a slower one. | On the first real cluster |
| A run that lasts longer than the one-hour provider credential | Crash tests |
| Whether the harness may be redistributed in a public image. The package says Apache-2.0, but the harness is a compiled program without public source. | Before a public release |
