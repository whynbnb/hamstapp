# Changelog

## Unreleased

### Launcher & interaction

- The Categories tab automatically shows an **Author's apps** category when more than 2 installed
  packages start with `me.whynbnb.*`; it can be turned off in Settings → Interaction and is on by
  default.

## 1.2

### Launcher & interaction

- App tap & hold setting: tap to launch / hold for info (default) or hold to launch / tap for info,
  unified across tiles, favourites, recent, recommendations, categories, app list, global search,
  usage trends, dialogs and app-info icons.
- Tile gestures (double tap / upward swipe), drag-into-folder, multi-select via the header button,
  page copy and layout lock.
- App shortcuts from the system long-press menu (requires 囤囤 as the default home app).
- Global search covering apps, categories, backup lists, snapshots and buried settings screens.
- Launch tab underline cross-fades at a loop wrap instead of sliding against the gesture; the
  virtual page is folded back after each wrap so repeated swipes cannot strand the indicator, and
  content always follows the finger.
- Collapsed nav button's long press is configurable (Launch / Apps / Settings / Sync …).
- Tile page labels, gestures and per-tile settings; unsupported tile types are kept with an
  explanation instead of being silently removed.

### App manager

- Hidden apps, custom icons, 整理与体检 (Health), per-app foreground usage and traffic, install
  source breakdown, change timeline, saved filters, bulk organize with undo.
- Quick search (filters as you type) and Advanced search (combined filters, sort and a live result
  count), with remembered filters and sort.
- Storage map treemap with details and temporary hide of the largest apps.
- Icons refresh promptly after an app update; a single icon can be force-refreshed from its
  detail page.
- Setup for web-app entries (standalone window or chosen browser), manifest detection with cookies
  and standard manifest addresses, fallback to the typed URL when no manifest exists, "detection
  address" advanced option, standalone icon re-fetch, error screen with Retry / Browser / Close,
  WebView fallback when the system WebView is missing, and detailed Launch log entries for
  WebView version, error codes, HTTP / certificate errors, renderer crashes and load timeouts.
- Web-entry start URLs are resolved against the redirected address; relative start URLs saved by
  older builds are repaired on open instead of being loaded as `file:///…`.

### Widgets & recommendations

- Home-screen widget with hourly recommendations whose taps count as launches.
- Widget options: hide app names, 4 / 6 / 8 app limit, rounded icons and partial-row layout (even /
  left / ends); a pill or a dot marks the current page in the 4×1 tab strip; a globe badge marks web
  apps.
- Recommendation layouts and usage-sorted lists keep their order while you are looking at them, so
  a launch never shifts the other icons.
- Favorites / category widget (per-instance content and 4 / 6 / 8 apps, editable from its gear).
- Categories and favorites sorting by name / install time / update time / size in either
  direction, shared with the widget; manual drag order for favorites; remembered grid / list views.
- Recommender overhaul: fills up to 8 slots with other-slot habits and sparse-history fallbacks,
  uses a shared workday model and a shared weekend model with down-weighted cross-type fallback,
  ranks by strength and prominence so habits are not crowded out, and features standout weekdays
  first on that weekday and time slot.

### Notifications

- Unread notification sheet can clear a single app or all unread manually, including packages with
  no launch entry or that are uninstalled; cleared timestamps are persisted natively so reconnecting
  the listener does not re-import old notifications.
- Disabling notification capture stops native recording and zeroes displayed counts.

### Data, settings & performance

- Auto snapshots, WebDAV backup, preview / merge import and snapshot-difference Markdown export.
- Queued, atomic settings saves so a preference file can no longer be lost.
- Icon lookups moved off the UI thread and icon saves batched, so lists and scans stay smooth.
- Startup speed-up and lower memory use: key state files are read synchronously, snapshots load on
  demand, background tasks wait for the first frame, and identical base64 icons share decoded bytes.
- Icon packs, font size / density, two-pane tablets, date-format and 24-hour settings.

## 1.1

- Permission audit; per-app storage / permissions / signature cards; storage manager and app usage
  ranking; 30 info tiles with their own settings; web-app entries with a standalone window or a
  browser of your choice; launcher shortcuts; date-format and 24-hour settings; "unsupported tile"
  handling instead of silent removal.

## 1.0

- First release: app manager, tile board and categories, snapshots and backup lists, remote APK
  sources with the APK analyzer, usage insights, export / import.
