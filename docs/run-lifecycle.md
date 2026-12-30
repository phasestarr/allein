# Run lifecycle

## From message to answer

1. The user sends a message. The API checks the [limits](limits.md), stores the message, and creates a run as `queued`. The database accepts only one unfinished run per thread, so two tabs cannot start two. The browser gives each message an ID, so sending it twice has no effect.
2. A worker claims the run and gets a sandbox. It reuses the thread's live sandbox if there is one; otherwise the provisioner creates one and the worker restores the save.
3. The worker copies new uploads into `/workspace/uploads` and starts the harness.
4. Events are stored in the database as they arrive, and browsers read them from there.
5. The agent finishes and the harness exits. The worker stores the files of its answers and records the result.
6. The worker stores a new save. The user can already send the next message, but its run waits until the save is complete.

### When a run ends

A run ends when the harness is idle, not when the first answer is complete. A command that takes longer than ten seconds continues in the background. The agent then ends its turn, often with a short note, and is woken when the command finishes. One run can therefore contain several answers, and the last one is the result.

A command that never finishes, such as a web server, would keep the run open. If the agent has answered and the remaining commands produce no output for [10 minutes](limits.md#runs-and-sandboxes), Allein stops them and the run succeeds.

### Reconnecting

No step depends on the browser. The API sends events to it as server-sent events (SSE), each with its number in the thread. After a reconnect, the browser sends the last number it received and gets everything after it. An empty signal every 15 seconds keeps the connection open while the agent is silent.

### When a worker stops

Workers stop whenever the app is updated, not only when something breaks. The run continues in its sandbox, and another worker takes over:

- **A worker claims a run for a limited time** and keeps extending the claim. When it stops doing so, another worker may take the run.
- **Every takeover raises a number in the run.** A worker that was only delayed still has the old number, and the database refuses its changes.
- **Every event has a number in its run that is stored only once.** Events that arrive again after a reconnect are ignored.
- **The database row comes first.** A sandbox or file is recorded before it is created, so whatever a stopped component leaves behind can be found.
- **A worker also understands the sandbox runtime of the previous release.** A sandbox keeps its image as long as it lives, so after an update new workers continue with older sandboxes.

## Saving

A save holds both `/workspace` and `/state`, each in an archive of its own. The model context changes with every run, but the workspace often does not, and it can be large. The database entry of a save points to both archives and is replaced in one step, so files and model context can never get out of step.

- A save is made **after every run**, not when the sandbox becomes idle. Once it is complete, losing the sandbox loses nothing.
- There are no saves during a run.
- Each thread keeps **one** save. The new archives are uploaded and verified, the database is switched to them, and only then are the replaced ones deleted.
- **The workspace is packed again only if it may have changed** since the last save: new uploads were copied in, or the agent used a tool other than `view_file` and `search_web`. Otherwise the new save keeps the existing workspace archive. Allein does not compare the files instead, because some changes [leave no trace](../tests/canonical/sandbox.md#disk) in their size and times.
- The database also records the checksums of the archives, the SDK version, the sandbox image and the last run that the save contains.
- The sandbox has no storage credentials. It sends the archives to the worker, which uploads them without unpacking them.
- The worker stops reading an archive that is clearly larger than the sandbox's volume. An intact sandbox never sends one, so this one counts as lost.

While a save is made, the harness is not running and the sandbox is [`saving`](domain-model.md#sandbox-states). A run that starts in the meantime waits, because files must not change while they are packed.

If object storage is unavailable, the sandbox becomes `unsaved` and is kept past its idle limit while the worker retries. The thread shows that recent work is not saved yet, and the user can keep working in the same sandbox.

### Cleaning up the workspace

When a run leaves the workspace at or above a [cleanup threshold](limits.md#runs-and-sandboxes), Allein asks the agent to remove what is no longer needed.

1. The run ends normally and its save is stored. Whatever happens next, nothing is lost.
2. The worker starts a cleanup run in the same sandbox. It tells the agent how large the workspace is and asks it to delete files that are not needed any more.
3. A new save replaces the first one.

- **The user sees only a [notice](user-interface.md#maintenance-notices)**, not the steps of the cleanup. The workspace file list changes as files disappear.
- **A message can be sent in the meantime.** Its run waits, as it does during a save.
- **It happens once each time the threshold is reached.** If the workspace is still too large afterwards, the user is told, and Allein does not ask again until the workspace has been below the threshold.
- **Its tokens count as usage of the user**, but it does not count toward the [concurrency limits](limits.md#concurrency).
- **Uploads and files in earlier answers stay available** in the conversation, because they are [stored separately](files.md).

## When something goes wrong

The main question is whether the sandbox is still alive. If it is, the agent's context matches its files, so the work is kept. If it is not, both are gone, so the thread returns to its save.

| Situation | Run | Files and model context |
|---|---|---|
| User stops the run | `cancelled` | Kept and saved, including partial files |
| Model unavailable after retries | `failed` | Kept and saved |
| A command uses too much memory or disk space | Continues | Kept; the command is [stopped](sandbox.md#sandbox-runtime). If a volume was over its size, the files changed last are deleted. |
| Run reaches the [time limit](limits.md#runs-and-sandboxes) | `failed` | Kept and saved |
| Workspace grows past its [limit](limits.md#runs-and-sandboxes) | Continues | Kept and saved |
| Node drained, with enough time to save | `failed` | Kept and saved |
| Provider rejects the conversation itself | `failed` | Discarded; the thread returns to its save |
| Cleanup run fails or reaches its time limit | – | Kept and saved as they are |
| Sandbox or node lost during a cleanup run | – | The thread returns to the save from before the cleanup; nothing is lost |
| Sandbox or node lost during a run | `interrupted` | Lost; the thread returns to its save |
| Sandbox or node lost after a run, before its save is complete | Unchanged | Lost; the thread returns to its previous save |

When a run does not end normally or its work is lost, the user sees a [notice](user-interface.md#notices-about-runs) and continues by sending the next message.

After a return to the save, the conversation still shows the lost run, although its file changes are undone and the agent does not remember it.

If the thread has no save yet, it starts again with an empty workspace. Uploaded files are stored separately and are copied in again.

The sandbox cannot change anything outside itself, so returning to a save fully undoes a run. Runs are still not repeated automatically, because a request that crashes its sandbox could do so forever.

When a node is drained, the worker stops the run and saves within the pod's termination period. If that does not finish in time, the sandbox counts as lost.

### What the agent is told

Apart from [cleanup runs](#cleaning-up-the-workspace), Allein sends the agent only what the user wrote, with one exception.

- **After a run that was lost while active**, nothing is added. The agent's memory comes from the save, just like its files. For the agent, the request never happened.
- **After a stopped run**, nothing is added either. The agent still remembers the request. It sometimes [continues the stopped task](../tests/canonical/harness.md#stopping) along with the next message. Users decide this in their own words, for example "continue" or "forget that and do this instead".
- **After a finished run that was lost before it was saved**, Allein adds a short note to the next message: the work of the last run may be missing. The user saw that run finish and may refer to its result, which the agent no longer knows. Allein notices this case because the save does not contain the thread's last finished run.

### Failures outside the sandbox

| Failure | Effect |
|---|---|
| Browser disconnects | None. |
| API or worker restarts | Browsers reconnect and another worker takes over. Runs continue. |
| Provisioner unavailable | Live sandboxes keep working. Runs that need a new one wait. |
| Model gateway unavailable | Active runs may fail, with their work kept. Threads can still be read. |
| Object storage unavailable, or [the wrong bucket](architecture.md#the-right-bucket) | Threads with a live sandbox continue. Threads that need a restore wait. No thread becomes read-only because of an outage. |
| A save is missing or damaged | The thread becomes `read_only`. Other threads are unaffected. |
| A new SDK version refuses an older save | The run fails. The thread stays `active` and keeps its save. |
| PostgreSQL unavailable | The app is unavailable. This is the only dependency it cannot work without. |

A save counts as damaged only when object storage confirms that one of its archives is missing, a checksum does not match, or the harness refuses to open it twice, in two different sandboxes.

A missing archive counts only if the worker has just confirmed that it is looking at [the right bucket](architecture.md#the-right-bucket).

A refusal by the harness counts only if the sandbox has the same SDK version that made the save. With another version, the cause may be the update and not the save, so a later release can still open it.

## Retention

- A sandbox is deleted after **5 minutes** without a run, or earlier if [another thread needs the room](limits.md#concurrency).
- A save is deleted **30 days** after the thread's last run. The thread then becomes `read_only` with the reason `expired`.
- Messages and attachments remain until the thread or the user is [deleted](data-model.md#deletion).

Operators can change both periods.
