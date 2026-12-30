# Domain model

These words have one meaning across the code, database, API and documentation.

```
User ── Thread ─┬─ Message ── Attachment
                ├─ Run ── Event
                ├─ Sandbox (0 or 1)
                └─ Save (0 or 1)
```

## Terms

| Term | Meaning |
|---|---|
| **User** | A person who has signed in. Users are fully independent of each other. |
| **User settings** | What a user can change for the whole app, such as their [display name](authentication.md#user-id-and-display-name). |
| **Login session** | The signed-in state of one browser. It belongs to [authentication](authentication.md) only and has no link to threads or runs. |
| **Thread** | One conversation and its workspace. Owned by exactly one user. It has a title and can be pinned. |
| **Message** | Something shown in the conversation, from the user or the agent. |
| **Run** | The work the agent does in response to one user message. |
| **Cleanup run** | A run that Allein starts by itself to [clean up the workspace](run-lifecycle.md#cleaning-up-the-workspace). It belongs to no message. "Run" alone always means a run of the user. |
| **Event** | One recorded step of progress in a run. Events are numbered in order within a thread. |
| **Attachment** | A file that belongs to a message, either uploaded by the user or included in an answer. |
| **File** | One object in object storage. Attachments and saves point to files. |
| **Workspace** | The files under `/workspace` that the agent works on. |
| **Model context** | The harness's own record of the conversation, including opaque model signatures. Allein stores it but never interprets it. |
| **Sandbox** | The temporary pod where a thread's runs execute. |
| **Save** | A stored copy of the workspace and the model context, taken together. |
| **Harness** | The `localharness` program shipped with the Antigravity SDK. It runs the agent loop and the native tools. |

Avoid the bare word "session". Use *login session*, *thread* or *sandbox*. The SDK's "conversation" is an implementation detail: each thread has one conversation ID.

## Two records of a conversation

Allein keeps two separate records, for different purposes.

- **Messages and events**, in PostgreSQL, are what the user sees. Allein owns this format.
- **Model context**, inside the save, is what the model remembers. The harness owns this format, and it may change between SDK versions.

The interface is always built from the first record. A thread therefore stays readable even when its model context can no longer be opened.

## Invariants

- A thread has at most one run that is not finished. A cleanup run is counted separately, and never works at the same time.
- A thread has at most one live sandbox. Each new sandbox gets a higher generation number, and messages from an older generation are ignored. The thread keeps the last number, so counting never starts again.
- A sandbox serves one thread only and is never reused for another.
- A thread points to at most one save, which always contains both the workspace and the model context.
- Event numbers in a thread only increase, and a stored event never changes.
- A finished run never becomes active again. Every message creates a new run.

## Thread states

| State | Meaning |
|---|---|
| `active` | The user can send messages. |
| `read_only` | Messages and attachments can be viewed and downloaded, but no new run can start. The reason is `expired` or `unrecoverable`. This state is final. |

Deleting a thread stops its run and removes its messages, events, attachments, save and sandbox. Runs and their token usage are kept as records without content. See [Data model](data-model.md#deletion).

## Run states

```
queued → starting → running → succeeded | failed | cancelled | interrupted
```

| State | Meaning |
|---|---|
| `queued` | Accepted, waiting for [app capacity](limits.md#concurrency). |
| `starting` | A sandbox is being prepared or restored. |
| `running` | The agent is working, or the files of its answer are being stored. |
| `succeeded` | The answer and its files are stored. |
| `failed` | The run ended with an error, reached the time limit, or was stopped because its node was drained. |
| `cancelled` | The user stopped it. |
| `interrupted` | The sandbox was lost while the run was active. |

A run can be cancelled, or can fail, from any unfinished state. A `queued` run is cancelled at once. Later, the request to stop is recorded and the worker carries it out. [Run lifecycle](run-lifecycle.md) describes what happens to files and context in each case.

Saving is not part of the run. It is a state of the sandbox.

## Sandbox states

```
creating → restoring → idle → busy → saving → idle
                                      ↕    ↘ cleaning → saving
                                   unsaved → busy
```

| State | Meaning | A new run | Deleted when idle or when room is needed |
|---|---|---|---|
| `creating` | The pod is starting. | Waits | No |
| `restoring` | The save is being unpacked. Skipped if there is none. | Waits | No |
| `busy` | A run is active. | Not accepted | No |
| `saving` | The save is being packed and uploaded. | Waits | No |
| `cleaning` | A cleanup run is active. | Waits | No |
| `idle` | Everything is saved. | Starts at once | Yes |
| `unsaved` | The last save failed. | Starts at once | No. Saving is repeated. |
| `deleting` | The pod is being removed. | Waits for a new sandbox | – |

A run that waits for its sandbox is `starting`.
