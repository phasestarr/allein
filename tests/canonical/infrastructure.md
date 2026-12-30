# Infrastructure

## VersityGW

All planned storage operations work:

| Operation | Result |
|---|---|
| Upload, download, size, partial download | Works, also with Korean file names |
| Multipart upload of 120 MB | Works, and the checksum matches after download |
| Upload with SHA-256 checksum | A wrong checksum is refused with 400 |
| Upload only if the object does not exist | An existing object is refused with 412 |
| Find and abort unfinished multipart uploads | Works |
| Delete one or many objects, also missing ones | Works |
| List by prefix | Works |
| Missing object or bucket | 404 with `NoSuchKey` or `NoSuchBucket` |
| Wrong credentials | 403 |

The two kinds of 404 are different error codes, so a deleted save can be told apart from a wrong bucket name. `HEAD` requests return no error code.

VersityGW has no lifecycle rules and no bucket quota setting. Allein must delete old objects itself.

## Argo CD

With the configuration, a migration Job and the Deployment in three sync waves:

- The migration runs before the application starts, on install and on upgrade.
- If it fails, the previous version keeps running. The next working release fixes the state and removes the old Jobs.
- The ConfigMap has already changed at that point, because it is in an earlier wave. An old pod that restarts then reads the new configuration.
- Pods without Argo CD labels in the same namespace are not touched.

### gVisor check

A chart with a sandbox namespace, a Job that checks gVisor and a Deployment, in three sync waves:

| Cluster | Result |
|---|---|
| gVisor works | The namespace is created, the Job succeeds after 3 seconds, and the application starts. |
| The `RuntimeClass` does not exist | No pod can be created. The Job fails at its time limit, and the application is not created. The event says `RuntimeClass "…" not found`. |
| The `RuntimeClass` exists, but the node has no gVisor | The same. The event says `no runtime for "…" is configured`. |
| The `RuntimeClass` starts normal containers | The Job fails at once, and the application is not created. |

A setting was then changed without a new chart version. With a hash in the Job's name, the sync succeeded and the old Job was removed. Without it, the sync failed, because a Job cannot be changed.

## Kubernetes

- A network policy can open two ports of the same pod to different clients. Each client reached its own port only.
- A `LimitRange` with a maximum for temporary storage refuses pods above it. A container that sets nothing gets the maximum as its limit **and its request**.

## PostgreSQL

Two ways to store a workspace list of 20,000 files, measured with PostgreSQL 18:

| Change of a few files | Time | Written to disk |
|---|---|---|
| The whole list is one JSON value | 66 ms | 336 KB |
| Each file has its own row | 0.3 ms | 0.5 KB |

Writing all 20,000 rows for the first time took 91 ms.
