# Limits

Limits protect the app from any single user and protect the operator from unexpected use. All of them are deployment settings. The defaults below are starting points. [Models and usage](../tests/canonical/models-and-usage.md#token-counts) shows what typical runs need.

## Concurrency

| Limit | Default | When reached |
|---|---|---|
| Unfinished runs per user | 3 | The message is not accepted, and the draft is kept. |
| Running runs in the app | 30 | The run waits as `queued`. |
| Live sandboxes in the app | 40 | The sandbox that has been idle longest is deleted. If none can be deleted, the run waits as `queued`. |
| Waiting time in the queue | 30 minutes | The run fails. |

A user can act on their own limit, so they are told immediately. They cannot act on the app's limits, so their run waits. The queue favors users with the fewest active runs.

Live sandboxes have their own limit because idle ones use resources too. It must not be lower than the number of running runs. Only a sandbox whose work is saved is deleted to make room, so nothing is lost: its thread gets a new sandbox with the next message.

Both app limits must fit the resources of the sandbox namespace. A Kubernetes `ResourceQuota` there acts as a second safeguard.

## Usage

Usage is measured in **net tokens**: input tokens that were not cached, plus output tokens, including reasoning. The Antigravity SDK uses the same definition for its budgets.

```
net tokens = promptTokenCount − cachedContentTokenCount + candidatesTokenCount + thoughtsTokenCount
```

These are the provider's field names. It reports no prices, so Allein does not calculate cost.

| Limit | Default |
|---|---|
| Per user, per week | 10 million |
| Whole app, per week | 200 million |

### Counting

A run makes many model requests, and the provider reports the usage of each one at the end of its response. The [model gateway](architecture.md#model-gateway) records these numbers as they arrive, so usage grows during a run.

- **Only reported numbers count.** Allein never estimates. A response that is cut off, for example because the user stops the run, reports no usage and therefore counts as nothing. Earlier requests of the same run still count.
- Text, image generation and web search requests are all counted. The SDK also reports usage, but its total leaves out image generation and web search, so it is not used for limits.
- If a response reports usage more than once, the values are running totals, so only the last one counts.
- Deleting a thread does not reduce usage, because its [usage records are kept](data-model.md#deletion).
- The sandbox cannot misreport usage, because the gateway reads the provider's numbers directly.

The gateway stores input, cached input, output and reasoning separately for each model and request.

### Reaching a limit

Usage limits are checked once, when a message is sent. If the user or the app has reached the limit, the message is not accepted, and the user sees when the limit resets.

**A run that was accepted always continues**, even if usage passes the limit while it waits or works. For example, with a limit of 10 million and 9.9 million used, a new run may start and use 500,000. The total is then 10.4 million, and the next message is refused. The total is stored as it is, not cut off at the limit.

How far usage can pass the limit is bounded by the number of unfinished runs and the [run duration](#runs-and-sandboxes).

### Weekly reset

A week starts on Monday at 00:00 UTC. Every usage record carries the start date of its week, and only the current week is added up. The limit therefore resets by itself. No scheduled job is needed, so none can fail and leave users locked out.

A manual reset by an [administrator](observability-and-administration.md) can later be added as an adjustment record.

## Runs and sandboxes

| Limit | Default |
|---|---|
| Run duration | 60 minutes |
| Background commands without output, after an answer | 10 minutes |
| Sandbox CPU | 1 core |
| Sandbox memory | 2 GiB |
| Volume for `/workspace` and `/state` | 4 GiB |
| Volume for `/tmp` | 1 GiB |
| Workspace size | 2.5 GiB |
| Size of one file that the agent writes | 1 GiB |
| Cleanup threshold, size | 2 GiB |
| Cleanup threshold, number of files | 20,000 |
| Duration of a workspace cleanup | 10 minutes |

The workspace limits do not stop a run. They act before and after it:

- **Before a run,** files that would bring the workspace over its size are [refused](files.md#uploads). The workspace size never blocks a message without files, so the user can always ask the agent to free space.
- **After a run,** the agent is asked to [clean up](run-lifecycle.md#cleaning-up-the-workspace) if the workspace has reached a cleanup threshold. The run itself has finished and is saved like any other.

The defaults fit together: below the cleanup threshold, there is always room for the [files of one message](#files-and-messages).

During a run, only commands that write too large a file or would fill the sandbox's volumes are [stopped](sandbox.md#sandbox-runtime).

## Files and messages

| Limit | Default |
|---|---|
| Size of one file | 100 MiB |
| Files per message | 10 |
| Files of one message together | 500 MiB |
| Uploaded files per thread | 100 |
| Files copied from the answers of one run | 20 |
| Text in one message | 100,000 characters |
| Thread title | 25 characters |
| Display name | 50 characters |

The file size limit applies to uploads and to files in answers. It is checked again after the [file gateway](files.md#file-gateway), because an adapter can change the size.

## Storage

| Limit | Default |
|---|---|
| Stored data per user | 10 GiB |
| Stored data in the app | Not set |

Attachments and saves both count. Allein adds up sizes from its own database.

The bucket's physical capacity is the storage operator's responsibility, but Allein cannot discover it: the S3 API has no portable way to ask for a quota. Without an app limit, a full bucket appears only as failed writes. Operators should therefore set the app limit somewhat below the real capacity.

When a storage limit is reached, uploads and new runs are refused. Active runs can still store their save, so real use can briefly go over the limit. Deleting threads frees space.
