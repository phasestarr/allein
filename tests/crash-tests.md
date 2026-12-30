# Crash tests

These tests check that Allein recovers as described in [Run lifecycle](../docs/run-lifecycle.md#when-something-goes-wrong). They need the finished app. They run on the [local cluster](README.md#local-cluster), with Allein, PostgreSQL and VersityGW installed.

For every test, check four things:

1. The app is usable again without manual work.
2. The run ends in the expected status, and the user sees why.
3. The thread accepts a new message, and the agent's memory matches its files.
4. Nothing is left behind: sandbox pods, stored objects, runs that never end.

## Sandbox

| # | Action | Expected |
|---|---|---|
| 1 | Delete the sandbox pod while a command runs | Run `interrupted`; thread returns to its save |
| 2 | Delete the sandbox pod between two runs | Next message restores the save; nothing is lost |
| 3 | Delete the sandbox pod after a run has ended, while its save is being stored | Run keeps its state; thread returns to its previous save; the user is told, and so is the agent with the next message |
| 4 | Delete the sandbox pod during a thread's first run | Thread starts again with an empty workspace and its uploads |
| 5 | Kill the harness process | Run `failed`; work is kept |
| 6 | Kill the sandbox runtime process | Same as losing the sandbox; no orphaned commands |
| 7 | Run a command that uses all memory | Only the command fails |
| 8 | Fill `/workspace` or `/tmp` quickly, with one large file and with many small ones | Only the command fails, the pod is not evicted, and the agent can still delete files |
| 9 | Exceed the cleanup threshold of the workspace | Run finishes and is saved, then a cleanup run follows and a smaller save replaces the first |
| 10 | Delete the sandbox pod during a cleanup run | Thread returns to the save from before the cleanup; nothing is lost |
| 11 | Drain the node | Run `failed` with its work saved if time allows, otherwise `interrupted` |
| 12 | Stop the node without warning | Run `interrupted`; the old pod is never used again |

## Application

| # | Action | Expected |
|---|---|---|
| 13 | Kill the API while an answer streams | Browser reconnects and misses no event |
| 14 | Kill the worker during a run | Another worker takes over; no event is lost or repeated |
| 15 | Kill the worker while it uploads a save | The previous save stays valid; the upload is repeated |
| 16 | Kill the worker after the upload, before the database is updated | Same, and the unused objects are removed |
| 17 | Pause a worker until its lease expires, then resume it | It cannot change the run any more |
| 18 | Kill the provisioner while it creates a sandbox | No duplicate and no forgotten pods |
| 19 | Kill the model gateway while an answer streams | The harness retries, or the run fails with its work kept |
| 20 | Kill the file gateway during an upload and a download | Only that transfer fails |
| 21 | Update all components while runs are active | Runs continue |

## Dependencies

| # | Action | Expected |
|---|---|---|
| 22 | Restart PostgreSQL during a run | Components reconnect; the run continues or fails cleanly |
| 23 | Stop PostgreSQL for five minutes | Runs still active in a sandbox are picked up again |
| 24 | Stop object storage after a run | Sandbox is kept, the save is retried, and the user sees that it is pending |
| 25 | Stop object storage before a restore | Run waits; the thread does **not** become read-only |
| 26 | Delete a save from the bucket | Thread becomes read-only; others are unaffected |
| 27 | Damage a save in the bucket | Same |
| 28 | Point the app to a wrong bucket that exists | No thread becomes read-only, and nothing is written to that bucket |
| 29 | Fill the bucket | Saves are retried; new runs are refused with a clear reason |
| 30 | Block the model provider | Runs fail with their work kept |
| 31 | Open a save that a newer SDK version refuses | Run `failed`; thread stays active and keeps its save |

## Long runs

| # | Action | Expected |
|---|---|---|
| 32 | Keep the gateway running for more than an hour | Provider credentials renew without a failed request |
| 33 | Reach the run time limit while a command runs | Run `failed`; work is saved |
| 34 | Run as many sandboxes as the app allows | Later runs wait in the queue; the node stays healthy |

Results belong in [canonical/](canonical/README.md).
