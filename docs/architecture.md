# Architecture

The agent runs in an untrusted sandbox. Everything that holds credentials or decides who may do what runs outside it.

```mermaid
flowchart LR
  browser([Browser]) -- HTTPS --> ingress[Ingress]
  subgraph app[Application namespace]
    web[Web app]
    api[API]
    files[File gateway]
    worker[Worker]
    provisioner[Provisioner]
    gateway[Model gateway]
  end
  subgraph sandboxes[Sandbox namespace]
    sandbox[Sandbox pod]
  end
  ingress --> web
  web -- /api --> api
  web -- /api/files --> files
  files --> api
  worker --> sandbox
  sandbox --> gateway
  provisioner --> kubernetes[(Kubernetes API)]
  gateway --> provider[(Vertex AI or Gemini API)]
  api & worker --> storage[(Object storage)]
  api & worker & provisioner & gateway --> database[(PostgreSQL)]
```

An arrow points from the side that opens the connection.

## Components

| Component | Responsibility | Notable access |
|---|---|---|
| **Web app** | Serves the user interface, and passes requests on to the API and the file gateway | API, file gateway |
| **API** | Sign-in, threads, live event stream | Database, object storage |
| **File gateway** | Carries every upload, preview and download | API only |
| **Worker** | Assigns runs to sandboxes, records events, stores saves, removes deleted files | Database, object storage, sandboxes |
| **Provisioner** | Creates and deletes sandbox pods | Database, Kubernetes API in the sandbox namespace only |
| **Model gateway** | Forwards model requests and adds the real credential | Database, model provider |
| **Sandbox** | Runs the harness and its tools | Model gateway only |

Only the provisioner has Kubernetes permissions. Permission to create pods also allows mounting any Secret in the same namespace, so sandboxes get their own namespace, which contains no application Secrets.

PostgreSQL is the only store for application state. There is no message broker. Components find work and new events by polling, and a worker [claims a run](run-lifecycle.md#when-a-worker-stops) for a limited time. This keeps the app independent of database features that need a dedicated connection.

## Why the harness runs inside the sandbox

Antigravity's file tools act on the disk of the machine where the harness runs, and the agent explores that disk mainly through its shell. Both must see the same files. Keeping the harness and the workspace in one container gives them that without replacing any native tool.

The cost is that every run needs a sandbox, even for a simple question.

The worker talks to the sandbox over HTTP, with streamed responses. The sandbox numbers its events and keeps them until they are acknowledged. After a lost connection, the worker asks for everything after the last number it stored. A worker can therefore restart and continue where it left off, and updating the app does not stop active runs.

## Model gateway

The harness normally holds a provider API key. In Allein it holds a **run token** instead, and sends its requests to the model gateway.

```
Harness ── run token ──▶ Model gateway ── real credential ──▶ Provider
        ◀──────────────── unmodified streamed response ────────
```

The SDK supports this directly: a model endpoint accepts a custom `base_url`. The harness still writes its own prompts, tool definitions and model signatures. The gateway does not change them, so agent behavior stays the same.

For each request, the gateway:

1. Checks the run token. It is valid for one run and stops working when the run ends.
2. Checks that the model and operation are allowed.
3. Replaces the token with the real credential and forwards the request.
4. Streams the response back and records the token usage it reports.

It does not check [usage limits](limits.md#usage). Those are checked when a message is sent, so they never stop a run.

Rules that follow from this:

- **The gateway runs with the app, not in the sandbox pod.** A sidecar would put the real credential next to untrusted code.
- **Every model must point to the gateway.** The harness uses one model for text and another for images. The SDK adds a default image model by itself, and that model bypasses the gateway unless it is configured too.
- **Provider-side tools use an allowlist.** Only Google Search is allowed. Tools that fetch arbitrary URLs would let sandbox code send data out through the provider.
- **Refused requests return 403.** The harness stops at once on 403 but keeps retrying on 429.
- **Provider errors pass through, with two exceptions.** The harness retries most temporary errors itself. It does not retry 500, so the gateway passes that on as 503. It gives up quickly when the image model is busy, so the gateway waits and retries those requests for up to 90 seconds.
- **Silence is normal.** The model can think or write a file for minutes before the first byte arrives. Timeouts on this path must allow for that.
- **The reason an answer ended is recorded.** An answer cut off by the provider's safety filter looks finished to the harness. Only the gateway can tell, so the user can be informed.
- **Prompts and responses are not logged.**

The gateway forwards requests without translating between APIs. The operator chooses either Vertex AI or the Gemini API, and the harness is configured to match. For Vertex AI, the harness is given the project and location, which appear in the request path, and the gateway rejects any other project.

Only the gateway's own service account can authenticate to the provider. With Vertex AI this needs no stored key; see [Model provider](deploy/model-provider.md).

## Trust boundaries

| Boundary | Protection |
|---|---|
| Browser to app | Login session cookie, and an ownership check on every request |
| Agent's text to browser | Links work only for files from the workspace, and the browser [loads nothing from other sites](user-interface.md#links-and-images). |
| Web app to files | Only the [file gateway](files.md#file-gateway) can connect to the port on which the API serves files. |
| Sandbox to node | gVisor |
| Sandbox to network | Network policy that allows only the model gateway |
| Sandbox to provider | Run token and the gateway allowlists |
| Sandbox to worker | The worker opens the connection and validates everything it receives. Network policy lets no other pod connect, and a [control token](sandbox.md#control-token) keeps out commands inside the sandbox. |

The web app is the only component that can be reached from outside. TLS ends in front of it, at the Ingress. Inside the cluster, Allein's own components and the sandboxes talk to each other without TLS.

Commands run by the agent share a container with the harness. They could read the run token or alter the thread's model context. The damage is limited to that thread and that run's usage, because the sandbox holds nothing else.

## Implementation

- **Web app:** TypeScript with React and Vite. nginx serves the built files and forwards `/api` to the API and `/api/files` to the file gateway. It passes data on as it arrives, because progress is streamed and uploads are large.
- **API, file gateway, worker, provisioner and model gateway:** Go. They are one program in one image, and each component starts it in a different role. Most of their work is passing streams along and calling Kubernetes.
- **Sandbox runtime:** Python, because the SDK is a Python library. Nothing else uses Python.
- **Images:** one for the web app, one for the Go program, and one for sandboxes. All three have the same version as the chart.
- **Between worker and sandbox:** HTTP. Large saves can be streamed without holding them in memory, and the SDK already brings an HTTP server.

## Stored files

Every object in object storage has a row in the [`file` table](data-model.md#files), and the row is written **before** the upload starts. Nothing in the bucket is therefore unknown to the database, except for [one marker](#the-right-bucket).

Uploads pass through the API or the worker, because the contents have to go somewhere. Deleting is different: it can be slow or fail, so nothing waits for it. The app only changes the database. At regular intervals, the worker removes:

- files that nothing points to any more;
- uploads that were not finished within 24 hours, including their unfinished parts.

The row is deleted last, so a removal that fails is repeated the next time.

### The right bucket

If a wrong setting pointed Allein to another bucket, every save would look deleted, and threads would become read-only for good. Allein therefore marks its bucket. At the first start, it writes the random ID of the installation to an object called `allein-installation`.

- The marker is checked when a component starts, and again before a save counts as missing.
- If it is absent or contains another ID, Allein treats this as an outage of the object storage. It writes nothing to that bucket, and the log names the reason.
- The database remembers that the marker was written, so Allein never writes it a second time by itself.
