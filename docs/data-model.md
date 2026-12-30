# Data model

How the [domain model](domain-model.md) is stored in PostgreSQL, and what happens to the data when something is deleted. Column names and types are set when the schema is written. All times are in UTC.

```
user
├─ user_settings
├─ login_session
└─ thread
   ├─ message ── attachment ─▶ file
   ├─ save ─▶ file (two: workspace and model context)
   ├─ workspace_file
   ├─ sandbox
   └─ run
      ├─ event
      └─ usage
```

## User data

| Table | Holds | When the user is deleted |
|---|---|---|
| `user` | [User ID, issuer and subject](authentication.md#user-identity) | Kept. Issuer and subject are cleared. |
| `user_settings` | What the user can change for the whole app, one row for each user. In v1 this is the display name. | Deleted |
| `login_session` | Hash of the cookie's identifier, and expiry times | Deleted |

Settings have their own table so that more can be added later without touching the identity.

## Content and records

The tables below `thread` are of two kinds. Some hold **content**: what users and the agent wrote or made. The others hold **records**: facts about what happened, such as times and token counts. Deleting removes the content and keeps the records.

| Table | Holds | When its thread is deleted |
|---|---|---|
| `thread` | Title, pin, state, last sandbox generation number | Kept. The title is cleared, and the time of deletion is set. |
| `message` | Text of the user's messages and the agent's answers | Deleted |
| `attachment` | Name of a file in a message, the links in an answer that belong to it, and which `file` it is | Deleted |
| `save` | SDK version, sandbox image and last run of a save, and which `file` each of its two archives is | Deleted |
| `file` | Owner, storage location, size, checksum, and whether it is `uploading` or `stored` | Deleted by the worker, after the object itself |
| `workspace_file` | Path, size and modification time of one file in the [workspace file list](user-interface.md#workspace-file-list) | Deleted |
| `sandbox` | Generation number, [state](domain-model.md#sandbox-states) and control token of the live sandbox | Deleted. The provisioner removes the pod. |
| `run` | State, times, kind of error, hash of the run token, which worker holds the run until when, and how often it was taken over | Kept |
| `event` | Reasoning, tool calls with their input and output, answer text, full error messages | Deleted |
| `usage` | Model, token counts and week of one model request, and why its answer ended | Kept |

- **`run` never holds content.** It stores only the kind of error. The full message can contain parts of the conversation, so it goes into an event.
- **`run` holds only a hash of the run token.** The model gateway compares hashes, so the database never contains a usable token.
- **`usage` is separate from `run`** because one run makes many model requests, often to different models. A request that reports no tokens still gets a row, without token counts, because the reason why its answer ended matters too.
- **The generation number is counted in `thread`**, because the `sandbox` row disappears with the sandbox.
- **`workspace_file` has one row for each file**, so a change in a large workspace [writes only the rows that changed](../tests/canonical/infrastructure.md#postgresql).
- **Files are not in the database.** The `file` table only describes what is in object storage. An attachment that has not been sent yet belongs to the user and has no message.

Records are kept without a time limit.

One more table, `installation`, has a single row. It holds the ID of the installation and whether the [bucket is marked](architecture.md#the-right-bucket) with it.

## Deletion

### Deleting a thread

One transaction cancels an unfinished run, clears the thread, and deletes the rows listed above. The thread then no longer exists for its user.

The records still count toward the [usage limits](limits.md#usage), so deleting a thread does not give tokens back. A model request that was in progress can still record its usage, because its run is still there.

### Deleting a user

All threads of the user are deleted in the same way, together with settings, login sessions and unsent uploads. The `user` row stays with its user ID only, so the app's total usage stays correct. The same person gets a new user at the next sign-in.

### Removing a user completely

Foreign keys cascade from `user` down to `usage`. Deleting the `user` row itself therefore removes everything about that user from the database, including the records. This is meant only for cases where nothing may remain.

### Files

A `file` row stands for one object in object storage. Attachments and saves point to it. Within a thread, several attachments can share a file, and a new save can keep the workspace archive of the one it replaces. Threads and users never share a file.

1. Before an upload, the row is created as `uploading`.
2. When the object is stored, one transaction changes the row to `stored` and creates the attachment or save that points to it. A save waits until both of its archives are stored.
3. When the last attachment or save that points to it is gone, the file is no longer needed. This is true after every kind of deletion, after a new save replaces the old one, and for [expired saves](run-lifecycle.md#retention).
4. The worker [removes the object](architecture.md#stored-files) and then the row.

| If this happens | Then |
|---|---|
| The browser disconnects during an upload | The API stops the upload and deletes the attempt. |
| The API or worker stops during an upload | The row stays `uploading`, and the worker removes it after 24 hours. |
| The object is stored but the database is not updated | The same. The user sees a failed upload. |

Deleting a user's row clears the owner of a file instead of deleting its row. Otherwise the worker could no longer find the object.
