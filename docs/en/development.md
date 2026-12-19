# Install, build & development

## Install

Download the latest `hamstapp-*-arm64-v8a.apk` from the
[Releases](https://github.com/whynbnb/hamstapp/releases) page and install it on an
**arm64-v8a** device running **Android 7.0+ (API 24)**.

Some features ask for extra grants and work without them:

- **Notification access** — unread badges. After granting, enable **Capture notifications** in the
  app's settings.
- **Usage access** — per-app sizes, screen time and data.
- **Install unknown apps** — installing from a remote source.
- **All-files / package visibility** — required for a full scan.

## Build from source

Requires the [Flutter SDK](https://docs.flutter.dev/get-started/install) (Dart 3) and the Android
SDK.

```bash
git clone https://github.com/whynbnb/hamstapp.git
cd hamstapp
flutter pub get

# Run on a connected device
flutter run

# Slim, obfuscated arm64-v8a release APK -> dist/
bash scripts/release.sh
```

`scripts/release.sh` runs `pub get`, `analyze`, `test`, builds a release APK (by default
`arm64-v8a`, obfuscated, with Dart symbols split out into a zip in `dist/`) and prints the APK
size and SHA-256. Useful options: `--abi arm64-v8a|armeabi-v7a|x86_64`, `--no-obfuscate`,
`--no-test`, `--no-analyze`, `--debug`, `--build-name`, `--build-number`, `--output DIR`,
`--proxy URL`. Run `bash scripts/release.sh --help` for the full list.

To test and lint manually:

```bash
flutter analyze
flutter test
```

## Tech stack

- **Flutter / Dart 3** with `provider` for state, `path_provider` for local JSON storage,
  `lpinyin` for search and `file_picker` for import/export.
- A small **Kotlin** `MethodChannel` plugin on top of the Android `PackageManager`: app scan &
  icons, launching, install / uninstall / share, APK parsing & signing, storage & usage statistics,
  permissions and app-ops, camera torch, FTP (`commons-net`), SMB (`jcifs-ng`) and vibration.
- **WebDAV** is implemented in Dart over HTTP.
- Native Android **home-screen widgets** (no Flutter engine, no background service) with a
  lightweight half-hour alarm for repainting.

## Project layout

- `lib/` — Flutter app (screens, widgets, state, utilities such as the recommender).
- `android/` — Kotlin `MethodChannel` plugin and native widget providers.
- `test/` — widget and unit tests.
- `docs/` — this documentation and screenshots.
- `scripts/` — release build helper.
