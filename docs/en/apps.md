# App manager, permissions & web apps

## App list & search

- Scan installed apps (optionally including system apps); the list is cached for instant launch.
  On startup and resume the list refreshes only if Android reports an install, update or removal.
- **Quick search** — the field at the top of the app list (hinted *Quick search*) filters as you
  type by **name, package, pinyin initials, full pinyin** or fuzzy subsequence. The × clears only
  the search text; **Advanced** beside it opens the full page; long-pressing the magnifier explains
  the split.
- **Advanced search** — combine a search with a scope (all / user / system), state (favorite,
  categorised, has a reason, unorganized, uninstalled…), category, sort order and grouping, plus
  recent searches. The bottom bar shows how many apps match; **Apply** writes the conditions to the
  list, which is never interrupted while you are still choosing. The × beside the field clears
  just the search text; only **Reset** clears everything. The `size:`, `cat:`, `source:` … syntax
  works in both, with its reference behind the ?.
- **Applied filters** stay visible above the list (scope, state, category); remove one
  individually or clear them all. The filter and sort you leave behind are remembered.
- **Saved filters** — name a set of conditions in Advanced Search and apply it again from the app
  list.
- **Organize in bulk** — tap **Select** in the header (app list, search results or a category),
  then add the selection to a category or backup list, favourite it, or hide it. Changes can be
  undone.

## Per-app page

Launch, favourite, pin to tiles, install **reason**, **note**, categories, usage stats, APK
analysis, export / share the APK, open the system app-info screen, uninstall — plus three cards:

- **Storage** — APK, data and cache, a proportion bar, and a shortcut into the system screen to
  clear it.
- **Permissions** — everything the app requests, sensitive and granted ones first, with a tap
  into the system permission screen.
- **Signature** — the certificate fingerprint (tap to copy), subject, validity, and flags for
  self-signed / multiple signers / rotated keys.

More on the app detail page:

- **Change timeline** — installs, updates, removals, and permission or certificate changes
  observed by scans. Long-press an app in the uninstalled list to see its timeline. History before
  囤囤 observed it is not backfilled.
- **Real usage** — per-app foreground time for today / 7 / 30 days and this month's traffic per
  app, straight from the system (usage access), next to 囤囤's own launch history.
- **Hidden apps** — hide an app from the list without deleting anything it carries (categories,
  reason, notes); the 「隐藏」 filter is where it comes back from.
- **Custom icons** — pick an image for any app; it is shrunk to 192 px and used everywhere (list,
  tiles, search) until you restore the launcher icon.
- **Icons follow app updates** — after an app is installed or updated, 囤囤 re-reads only the icons
  that changed (judged by the system's install / update time) on start-up, when it returns to the
  foreground, or on a scan. If one icon is still wrong, the app detail menu has **Force refresh
  icon**, which skips both the in-memory and on-disk copies and asks the system again.

## Health & maintenance

- **整理与体检 (Health)** — one screen for the things worth noticing: updates that added sensitive
  permissions or changed signer, the install-source breakdown, apps sharing a name (highlighted
  when their certificates differ), packages with several downloaded versions, and the hidden apps.
- **Uninstall records** — when an app disappears it is kept together with the reason you give, so
  reinstalls and snapshots stay meaningful.
- **Share into Hamstapp** — share a link or an APK from Android to open the web entry editor or
  APK analyzer.

## Permissions & storage

- **Permission audit** — the other direction: for each capability, who holds it. Covers
  microphone, camera, location (and background location), contacts, phone & call log, SMS,
  photos / music / files, calendar, body sensors, notifications, draw-over-other-apps,
  install-unknown-apps, modify system settings, usage access, notification access, accessibility
  and the battery-optimisation whitelist — each entry taps through to the app.
- **Storage manager** — what 囤囤 itself is using (icon cache, scan cache, downloaded APKs, scratch
  files, other data), with per-row clearing, plus an **app usage ranking**. Switch the ranking to
  an area-proportional **treemap**: tap a tile for details, open the app or jump to the system
  clear screen; tiny items are grouped and can still be expanded; the largest apps can be
  temporarily hidden. Android 7 and devices without usage access can still compare APK files,
  including installed splits.
- Storage statistics can use the system total (APK + data + cache) or **APK files only**
  (including split APKs).
- Where Android requires a grant — *usage access* for per-app sizes, screen time and data — the
  screen says so and offers the switch instead of showing zeros.

## Web apps

- Installed **web apps** (WebAPK / Trusted Web Activity) are detected during a scan and marked
  with a 🌐; inspect them from Settings → 网页应用检测 (Web app detection).
- Add a website by hand and it becomes a first-class entry: same list, tiles, favourites,
  categories, search and usage log as an app, with its own icon.
- 囤囤 reads the site's **web app manifest** (name, start URL, scope, display mode, theme /
  background colour, icons) and opens it the way the site asks for: a **standalone window** (its
  own task, no address bar, per-entry status-bar behaviour), or handed to a **browser you choose**.
- Leave the manifest's scope and the window stays, but shows an address bar — the standard's rule
  for sign-in pages on another host — so logins keep the same session instead of being thrown to a
  browser.
- This is 囤囤's own WebView host, so it does not share cookies with your browser; when a tap needs
  a real browser, 囤囤 asks the system where the URL would go and prefers an installed web app, so
  it can open in the browser's own app window when one exists.
- Identification carries the window's own cookies (where the platform exposes them) and probes the
  standard manifest addresses (`/manifest.json`, `/site.webmanifest`, `/manifest.webmanifest`), so
  a site that bounces anonymous visitors to a login / activation page can still be recognised; a
  redirect to a *different* site never donates its manifest.
- With no manifest the entry always launches the address you typed — not the redirect target.
  Saved relative start URLs from older builds are repaired on open against the redirected address
  instead of being loaded as `file:///…`. An advanced **detection address** can name the manifest
  or a signed-in page when even that is not enough.
- A web entry's detail menu can **fetch the icon again** on its own (manifest icon first, then the
  page's), leaving its name, address and open mode untouched.
- A page that will not open does not leave just a splash: a load error, a bad certificate, a dead
  renderer or 30 seconds without finishing shows **Retry / Open in browser / Close**, and a missing
  or disabled system WebView falls back to the browser by itself.
- With the log switched on (Settings → Log), window creation, the WebView provider and version,
  load error codes and URLs, HTTP status, certificate errors, renderer termination and load
  timeouts are written under the **Launch** filter, so a page that will not open can be diagnosed.
