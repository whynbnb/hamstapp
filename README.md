<p align="center">
  <img src="assets/app_icon.png" width="128" alt="Hamstapp icon" />
</p>

<h1 align="center">Hamstapp · 囤囤</h1>

<p align="center"><b>A local-first Android app &amp; APK manager, with a fully customisable launcher.</b></p>

<p align="center">
  <b>English</b> ｜ <a href="README.zh-CN.md">简体中文</a> ｜ <a href="docs/README.md">Docs / 文档</a>
</p>

<p align="center">
  <a href="https://flutter.dev"><img alt="Flutter" src="https://img.shields.io/badge/Flutter-3-02569B?logo=flutter&logoColor=white"></a>
  <a href="https://dart.dev"><img alt="Dart" src="https://img.shields.io/badge/Dart-3-0175C2?logo=dart&logoColor=white"></a>
  <img alt="Platform" src="https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white">
  <img alt="minSdk" src="https://img.shields.io/badge/minSdk-24-blue">
  <img alt="version" src="https://img.shields.io/badge/version-1.2-orange">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/License-MIT-yellow.svg"></a>
</p>

> Made with Vibe Coding (DeepSeek V4.1 Flash 1214 / OpenCode / HITL)

---

**Hamstapp** (囤囤, *tún tún* — “to hoard”) keeps track of everything installed on your phone:
why you installed each app, what you use it for, and which apps you actually launch — and turns
that into a fast, fully customisable launcher. Everything is stored locally: no account, no
analytics, no telemetry.

> **The name** — *Hamstapp* is **Hamster** + **App**: a hamster stuffing apps into its cheeks,
> paired with 囤囤 (*tún tún*, “to hoard”).

## 📸 Screenshots

<p align="center">
  <img src="docs/en-tiles.jpg" width="240" alt="Tile board">
  <img src="docs/en-categories.jpg" width="240" alt="Categories">
  <img src="docs/en-sync.jpg" width="240" alt="Remote APK sources">
</p>

## ✨ What it does

### 🚀 Launcher
- **Tile board** with resizable tiles (1×1–6×6), multiple pages, folders, two styles and 30 kinds
  of live **info tiles** (clock, battery, storage, data, app shortcuts, snapshots, torch, notes…).
- **App tap & hold** setting: tap to launch / hold for info (default) or hold to launch / tap for
  info, unified across the app. Optional double-tap / swipe **tile gestures**.
- **Categories, favorites and recent** with grid/list views, sorting and manual ordering; recent
  lists keep their order while you look at them.
- **Unread notification badges** (count / dot / hidden) with manual clear per app or all at once.
- **Global search**, multi-select, page copy, layout lock and system long-press app shortcuts.
- Full guide: [Launcher & home-screen widgets](docs/en/launcher.md).

### 🖥 Home-screen widgets
- Native Android widgets (no Flutter engine, no background service): **hourly recommended apps**,
  a **4×1 tile page strip**, and a **4×2 favorites / category widget**.
- Tap-to-launch tiles count as launches; layouts stay put within the hour.
- Options for hidden labels, 4 / 6 / 8 apps, rounded icons and partial-row alignment.
- Full guide: [Launcher & home-screen widgets](docs/en/launcher.md#home-screen-widgets).

### 📦 App manager & web apps
- Quick and advanced search, saved filters, bulk organize and a detailed per-app page with
  storage, permission and signature cards.
- Hidden apps, custom icons, health checks, change timeline, real foreground usage and traffic,
  storage treemap, permission audit and storage manager.
- **Web apps** with manifest-aware standalone windows or your chosen browser.
- Full guide: [App manager, permissions & web apps](docs/en/apps.md).

### 🌐 Remote APK sources & analyzer
- Browse and install from **FTP / SMB / WebDAV** sources with download cache and version history.
- **APK analyzer**: hashes, permissions, ABIs, DEX, v1/v2/v3 signatures, detected frameworks and
  file-size treemap.
- Full guide: [Remote APK sources & APK analyzer](docs/en/apk-sources.md).

### 📈 Usage insights & recommendations
- Stats over 7 / 30 / 90 days and time-of-day recommendations learned from your habits.
- Shared workday / weekend models, standout weekday focus for a specific day and slot, and gap
  filling up to 8 apps.
- Full guide: [Usage insights & recommendations](docs/en/insights.md).

### 🔒 Data, backup & privacy
- Snapshots, backup lists, JSON export / import (with preview and merge), WebDAV backup and
  opt-in automatic snapshots.
- Offline by default; all data and notification badges stay on-device.
- Full guide: [Data, backup & privacy](docs/en/backup-and-privacy.md).

### 🎨 Interface
- Light / dark / system theme, custom seed colour, Chinese & English, five date formats and
  12/24-hour time.
- Bottom bar, side rail or collapsed navigation; icon packs, font scale, list density, tablet
  two-pane layout and adjustable haptics.
- Full guide: [Interface & personalisation](docs/en/interface.md).

## 📥 Install

Download the latest `hamstapp-*-arm64-v8a.apk` from
[Releases](https://github.com/whynbnb/hamstapp/releases) and install it on an **arm64-v8a**
device running **Android 7.0+ (API 24)**.

Some features ask for optional grants: **notification access** (unread badges), **usage access**
(per-app sizes, screen time, data), **install unknown apps** (installing from a source) and
**all-files / package visibility** (full scans). See
[Install, build & development](docs/en/development.md#install).

## 🛠 Build from source

Requires the [Flutter SDK](https://docs.flutter.dev/get-started/install) (Dart 3) and the Android
SDK.

```bash
git clone https://github.com/whynbnb/hamstapp.git
cd hamstapp
flutter pub get

flutter run                  # run on a connected device
bash scripts/release.sh      # slim, obfuscated arm64-v8a release APK -> dist/
```

See [Install, build & development](docs/en/development.md) for options and the tech stack.

## 🚫 Not planned

- **Freezing / disabling apps** — needs Shizuku, root or device-owner.
- **Autostart / background management** — requires hard-coding vendor ROM components.
- **Battery-drain ranking** — needs system-level permissions.
- **Weather or other cloud data** — conflicts with the offline-by-default design.
- **Accounts / a sync service** — no account, no telemetry, no server of ours.

## 📝 Changelog

See the full [changelog](docs/en/changelog.md).

- **1.2** — unified app tap & hold setting, manual unread notification clearing, recommendation
  overhaul (gap filling, shared workday/weekend models, standout weekdays), startup and memory
  optimisations, home-screen widgets, tile gestures, hidden apps and custom icons, web-app
  improvements, atomic settings saves and full bilingual docs.
- **1.1** — permission audit, per-app cards, storage manager, 30 info tiles, web-app entries,
  launcher shortcuts, date/time settings.
- **1.0** — first release.

## 📄 License

Released under the [MIT License](LICENSE).

Copyright (c) 2026 0x574859
