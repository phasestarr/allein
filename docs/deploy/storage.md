# Database and storage

## PostgreSQL

Allein needs one connection URI for a database it owns. Any standard PostgreSQL server works. Connection poolers such as PgBouncer are not tested or officially supported.

## Object storage

v1 uses the S3 API and needs only its basic operations: reading, writing, listing and deleting objects, and multipart uploads. It does not rely on lifecycle rules, bucket quotas or versioning, because not every S3-compatible service offers them. Allein deletes expired data and abandoned multipart uploads itself.

Storage with a different API, such as Azure Blob Storage, needs an S3-compatible service in front of it.

Give Allein a bucket of its own. At the first start, Allein marks it with an object called `allein-installation`. From then on, it refuses to work with a bucket [that lacks this object](../architecture.md#the-right-bucket) or belongs to another installation.

- **To move to another bucket,** copy all objects, including this one.
- **To continue with an empty bucket,** for example after the old one was lost, create the object yourself. The log shows the content it needs. Threads whose saves are gone then become read-only when they are used.

### VersityGW

[VersityGW](https://github.com/versity/versitygw) provides the S3 API on top of a file system. When using it:

- **Turn on `--fsync`.** It is off by default, so a file that was reported as stored can still be lost in a power failure. Allein deletes a thread's old save once the new one is reported as stored.
- **Create a separate user and bucket for Allein** instead of using the root credentials.
- **Back up the underlying disk.** VersityGW does not make a single disk redundant.
- **Check file locking before running several replicas** on a shared file system. Its documentation explains the requirements.

A full disk is reported as `InsufficientStorage` or `QuotaExceeded`. Allein treats both as a storage outage.

## Backups

Back up both the database and the bucket. If only the database is lost, restore it to the latest possible moment.

An older database no longer matches the bucket, because Allein deletes a save as soon as a newer one replaces it. After such a restore:

- threads that were used since the backup become read-only when they are used again, and show their messages up to the backup;
- attachments that were deleted since the backup are listed but cannot be downloaded;
- files that were stored since the backup stay in the bucket, because the database does not know them.

If the bucket has to be restored too, use copies of both from the same time.
