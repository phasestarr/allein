# Product

Allein gives people the Antigravity agent experience in a browser. The agent runs on the server, so a task continues when the user closes the tab, loses the network, or switches devices.

The first deployment is for employees of one company, but the project is open source and must work on any suitable Kubernetes cluster.

## Principles

When two goals conflict, these decide.

1. **The app comes first.** A failure in one thread stays in that thread. Losing a run is acceptable; losing the app is not.
2. **Native tools come first.** Antigravity's own tools are switched on or off, never reimplemented. The quality of the agent depends on them.
3. **The agent speaks for itself.** The interface shows what the harness sends. Allein adds no labels, summaries or translations, and gives the agent as few instructions of its own as possible.
4. **The server is the source of truth.** The browser only displays state. Every request is checked for ownership on the server.
5. **A run does not depend on a connection.** Browsers can disconnect and reconnect at any time.
6. **The sandbox is not trusted.** It has no internet access and never holds a real credential. Everything that comes out of it is treated like user input.
7. **Files and model context move together.** They are saved as one unit and restored as one unit.
8. **Usage limits never stop a run.** They decide only whether a new one may start.
9. **Runs are never repeated automatically.** After a failure, the user decides what to send next.
10. **Files are checked for existence, not quality.** Whether a file is correct or useful is between the user and the agent.
11. **Every file passes through the file gateway.** Organizations can apply their own policy there without changing Allein.
12. **Operators own infrastructure.** Allein connects to a database, bucket and identity provider that already exist. Company-specific logic stays out of the core.

## v1 scope

- Sign-in with Microsoft Entra ID, behind a provider-neutral OIDC layer.
- Independent users, each with their own threads, which they can pin, rename and delete.
- Agent runs that continue without a browser, with live progress and reconnection.
- A sandbox per thread, created on demand and removed when idle.
- File upload and download, image previews, and files shown inside answers.
- Image generation.
- A read-only list of the files in the thread's workspace.
- Limits on concurrency, usage and storage, per user and for the whole app.

## Out of scope for v1

- Sharing threads, user groups, or linking accounts from different identity providers.
- Editing files or viewing diffs in the workspace list.
- Approving individual tool calls. The sandbox is the safety boundary.
- Sending a message while a run is in progress. The user can stop the run instead.
- Subagents and scheduled tasks. See [Sandbox](sandbox.md#tools).
- Installing packages from the internet inside the sandbox.
- Choosing models, or continuing a thread with a different one. v1 uses the Antigravity SDK's default models.
- Keeping unused sandboxes ready in advance. Starting one takes [a few seconds](../tests/canonical/sandbox.md#speed).
- Continuing a read-only thread as a new thread. Users can copy what they need.
- An administration interface. See [Observability and administration](observability-and-administration.md).
