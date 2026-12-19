# Data, backup & privacy

## Local-first by design

- Everything is stored locally: **no account, no analytics, no telemetry**.
- **Offline by default** — the only network access is the remote sources you configure yourself.
- **Notification badges** are read on-device from the system notification access you grant; nothing
  is uploaded.
- **Opt-in log** (off by default, Settings → Log) records scan / install / sync / launch /
  notification events on-device; filter it by module and copy the result when reporting a problem.

## Snapshots & backup lists

- **Snapshots** capture the installed list and all your annotations (including app icons), so you
  can **diff** two points in time (added / removed / updated) and **restore** annotations later.
- **Snapshot difference export** — the comparison page writes its result (versions, new/removed
  permissions, signer changes) to a Markdown file.
- **Automatic snapshots** — off by default; when enabled, a scan that finds changes after N days
  takes one on its own.
- **Backup lists** are curated sets of packages with installed / missing counts — handy as
  reinstall checklists. Open a missing item to find cached APK versions by package name and compare
  signing certificates with snapshots before opening the system installer; you can also look the
  app up on Google Play or copy its package name. Install state is confirmed by a system scan.

## Export, import & WebDAV backup

- **Export / import** the whole state as one JSON package. Import shows what the package holds and
  how much of it is already here, and can **merge** instead of replacing everything.
- **Back up to WebDAV** — write the package into one of the configured WebDAV folders, and restore
  from the list of backups there (same preview / merge step).
- Full JSON backups can contain saved sync-source credentials and are **not encrypted** by the app.
- Export/import also carries the launch log (used for recommendations and usage insights).

## Caches & icons

- A persistent **icon cache** so icons appear instantly, stamped with the app version each icon was
  read from so an update only re-reads the icons that changed; a full refresh is in Settings.
- Icon lookups run off the UI thread and icon saves are batched, so lists and scans stay smooth.
- Settings saves are queued and written atomically so a preference file is not lost by concurrent
  writes.
