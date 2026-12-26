# Launcher & home-screen widgets

Hamstapp doubles as a fully customisable Android launcher. Everything below is optional: the
app also works as a plain app and APK manager.

## Tile board

- A free-form grid where each app is a tile you can move and resize (**1×1 up to 6×6**), on
  multiple pages.
- Per-tile settings for label, padding and border; two looks: **Colorful** and **Glass**.
- Tile edits happen in edit mode: add apps or info tiles, long-press and drag to move, drag the
  bottom-right corner to resize, then tap **Done**.
- Swipe pages horizontally; swipe the empty area to switch launch sub-tabs.

### Info tiles

30 kinds of live tiles that need no app behind them, in five groups the picker can filter by:

- **Readings** — clock, date, battery (percentage, temperature or both), storage, RAM, today's
  screen time, this month's mobile + Wi-Fi data, next alarm, uptime, live network speed, unread
  total.
- **Apps** — recently used, most used (or suggested for this time of day), new installs, long
  unused, favourites, biggest, and **folders** (a category, or a hand-picked set, opening as a
  grid).
- **囤囤** — the latest snapshot and what changed since, apps still to sort out, the download
  cache, and a backup list's installed / missing counts.
- **Tools** — torch, quick dial, countdown, world clock (optional date, or its difference from
  today), a note, and a battery / RAM / storage / data overview.
- **Actions** — scan apps, take a snapshot, search apps, open the storage manager.

Each tile has its own settings (edit mode → tap a tile → **Tile settings**). If a future version
stops supporting a tile type, the tile is kept as an **unsupported tile** and asks whether to
remove it instead of disappearing silently.

### Gestures & interaction

- **App tap & hold** (Settings → App tap & hold) decides what a tap and a long press do across
  the app: **tap to launch · hold for info** (default) or **hold to launch · tap for info**. It
  applies to tiles, favourites, recent, recommendations, categories, the app list, global search,
  usage trends, dialogs and app icons inside info tiles. In a manually ordered favourites grid a
  secondary corner button opens info so it does not conflict with drag-to-reorder.
- **Tile gestures** — bind an action to a double tap or an upward swipe on any tile (open the app,
  its details, search, or jump to a page). Off by default, so a plain tap launches instantly.
- **Folders** — drag one tile onto another to make a real folder; drop onto an existing folder to
  add to it.
- **Multi-select** — use the **Select** button in the header to delete a batch or move it to
  another page.
- **Copy a page** with all its tiles.
- **Lock the layout** so nothing moves by accident.
- **App shortcuts** — long-press a tile to open the app's own long-press menu (WeChat's "Scan",
  …). Android only shows these to the current launcher, so 囤囤 must be the default home app;
  otherwise the menu explains why instead of failing silently.
- **Launcher shortcuts** — long-press 囤囤's own icon for *Scan apps*, *Recent* and *Tiles*.

### Navigation & search

- **Global search** — one search button in the header covers apps (including web entries),
  categories, backup lists, snapshots and a handful of screens otherwise buried in Settings.
- **Categories** — group apps with an emoji and a colour; reorder by hand or by name / count.
  The Categories tab also automatically shows an **Author's apps** (🧑‍💻) category when more
  than 2 installed packages start with `me.whynbnb.*`; turn it off in Settings → Interaction.
  A category shows its apps in a grid or list (remembered), and can be sorted by name / install
  time / update time / size in either direction.
- **Favorites** — a quick grid/list of the apps you starred, with the same sorting options plus a
  **manual order** (drag an icon in the grid, or the right-hand handle in the list). The choice is
  remembered and shared with the favourites widget.
- **Recent** — launch history with *all / today / 7-day / 30-day* filters, sorted by recency or
  frequency, plus time-of-day **recommendations** learned from your habits (see
  [Insights](insights.md)).
- **Stable lists** — the Recent list fixes its order when you enter the tab; launching an app
  updates its count and time without making other rows jump, and it re-sorts when you come back.
  Usage-sorted info tiles (最近使用 / 常用 / 长期未打开) behave the same while their page stays
  open.

### Notification badges

- Grant notification access, turn on **Capture notifications**, and app icons get an unread
  bubble: choose **count / dot / hidden**, set separately for the tile board, page chips and other
  surfaces.
- Badges follow **unread** semantics: dismissing a notification keeps the bubble; it clears when
  you open the notification, the app withdraws it, or you launch the app from 囤囤.
- **Manual clearing** — the unread sheet has a clear button on every row and **Clear all** in the
  header. It works even for packages with no launch entry or for uninstalled packages. Cleared
  state is timestamped natively so reconnecting the listener does not re-import old notifications.
- Turning **Capture notifications** off stops native capture and zeroes all displayed counts until
  it is turned back on.

## Home-screen widgets

Native Android widgets: no Flutter engine and no background service.

### Recommended apps

- Shows the same apps as **Recent → Recommendations** for the current hour — at most two rows —
  or the most used / pinned apps when there are no suggestions yet. Follows the system light /
  dark theme.
- **Icons stay put within the hour.** The layout picked for the current hour is kept even when you
  launch one of its apps, so the grid never shifts under your finger. It refreshes at the next
  hour, or right away from the refresh button in the widget settings. Recent → Recommendations
  follows the same rule.
- **A tap launches directly and still counts.** Widget taps are recorded natively and merged into
  囤囤's launch log the next time it opens, so the app also appears in Recent, usage trends and
  later recommendations. Apps launch through the same pinned launcher entry as the tile board
  (icon, label and activity).
- Web apps open in their own window (or the chosen browser) and carry a small globe badge on the
  corner of the icon, matching the **Web** tag in the app list.
- The header's right side has three shortcuts — **Apps**, **Recent** and **Search** — so the panel
  is useful even when the suggested app is not the one you want.
- **Options** (Settings → Tiles → Home screen widget): hide app names for a tighter grid, cap it at
  **4 / 6 / 8 apps** (4 fills exactly one row), lay out a partial row **evenly**, **packed left**
  or **pushed to the two ends**, and clip icons to **rounded squares** (icons keep their own
  silhouette by default).
- Add it from **Settings → Tiles → Home screen widget**; that screen has a live preview and a
  switch to hide app names. A lightweight half-hour alarm keeps repainting it (and switching to
  the current hour's suggestions) even when 囤囤 has not been opened; the suggestion data is
  recomputed whenever 囤囤 runs, while the current hour's layout stays put.

### Tile page tabs (4×1)

- A slim second widget with the tile board's pages; tap a tab to open that page in 囤囤.
- Only the current page is marked — the rest are plain labels, so a short list never turns into
  stretched grey buttons. The marker can be a pill behind the label or a small dot underneath it.
- Emoji page names are drawn large (up to 30sp) and shrink step by step as pages are added; only
  when they truly cannot fit do they share the row equally (with a "…" for the rest).
- Its page list is pushed whenever the tabs change, so it does not need a periodic refresh.

### Favorites / category widget (4×2)

- A third widget showing **favorites** or one **category**. Each instance chooses its own content
  and count (**4 / 6 / 8**), so several can sit side by side; the gear in its header reopens the
  choice.
- The order follows the category / favourites screen and is pushed from the app.
- Favorites, the category list and a category's apps all have grid and list views, switched from
  their header and remembered (favorites start as a grid; the category list and category app
  screens as lists).
