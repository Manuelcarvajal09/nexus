# Storage Safety

Nexus stores production data at `/Users/manuel/Documents/Nexus/data`. This is a legacy hardcoded path defined by `Constants.dataDirectory`.

The directory is sensitive clipboard history. Back it up only with Nexus stopped, using `ditto` so SQLite sidecars and Core Data external blobs remain consistent. A valid backup contains `Nexus.sqlite`, `Nexus.sqlite-wal`, `Nexus.sqlite-shm`, and `.Nexus_SUPPORT/` when present.

`StorageService` must preserve a store that cannot be opened. It may log and refuse persistence, but it must never remove, truncate, or recreate user history automatically.
