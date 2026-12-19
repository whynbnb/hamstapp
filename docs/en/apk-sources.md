# Remote APK sources & APK analyzer

## Remote sources

Browse and install from **FTP**, **SMB / Samba** and **WebDAV** sources.

- At a glance: new, update, already installed, or newer-than-yours; one-tap download + install.
- **Explicit refresh** — the refresh button in the header, or pull down; a thin bar shows the
  reload.
- Sort the list **by name** (pinyin-aware) or **by update time** (newest first); the choice is
  remembered.
- Download **cache** with per-file version history, *keep all versions*, orphan cleanup and size
  reporting. Tap to install; long-press or ⋮ can fetch info, re-fetch ignoring the cache, or delete
  one cached item.
- **WebDAV** is implemented in Dart over HTTP. HTTPS WebDAV requires a valid, trusted certificate;
  certificate bypass and cross-origin redirects are unsupported. FTP and HTTP WebDAV are
  unencrypted.

## APK analyzer

Open from the app list's **APK analysis** button, or share an APK file to 囤囤.

- **Hashes & manifest** — SHA-256 / MD5, manifest flags, component counts, permissions & features.
- **Structure** — native ABIs / DEX / zip breakdown.
- **Signing** — v1 / v2 / v3 signing certificates, including a signature match check against the
  installed app before updating.
- **APK technologies and libraries** — inspect the clues behind Flutter, React Native, Unity, .NET,
  Kotlin, Compose, and other matches. Browse DLLs, native `.so` files and AOT libraries by size or
  ABI. Supported .NET Android assembly stores show assembly names and image sizes; legacy
  manifests show names.
- **APK file sizes** — a drill-down treemap and ranked file list for compressed and uncompressed
  sizes, with ZIP and signing overhead reported separately.
- Analysis covers one APK at a time. It does not decompile code, unpack nested archives, or measure
  installed storage. Fingerprints can miss obfuscated code or unsupported formats, and the detail
  view limits very large indexes and DEX scans.

## Security notes

- Full JSON backups can contain saved sync-source credentials and are not encrypted by the app.
- Only the remote sources you configure yourself trigger network access; see
  [Data & privacy](backup-and-privacy.md).
