package me.whynbnb.hamstapp

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject

/** One stored notification: when it arrived and how much it is worth. */
class UnreadEntry(val pkg: String, val key: String, val at: Long, val declared: Int)

/**
 * Persisted set of **unread** notifications, grouped by package.
 *
 * The launcher's badges use "unread" semantics rather than mirroring the
 * notification shade: a notification stays unread after the user dismisses it
 * (or clears the whole shade) and only becomes read when the user opens it, the
 * owning app withdraws it, or the app is launched from the launcher.
 *
 * The count follows the algorithm the system launchers use (documented by
 * Xiaomi for HyperOS, and nubia behaves the same): every notification in the
 * shade contributes its declared `messageCount`
 * ([android.app.Notification.getNumber], e.g. "5 unread messages"), defaulting
 * to 1, and the per-app total is their sum — group summaries included, since a
 * summary is itself a notification in the shade.
 *
 * State is kept in memory and mirrored to [SharedPreferences] so badges survive
 * restarts. Keys come from [StatusBarNotification.getKey]: an update carrying a
 * declared count replaces that count, while a key without one is treated as a
 * repost (how apps like QQ push new messages) and contributes one per POST.
 * Group summaries use a synthetic per-group key and do not grow when the
 * system reposts them.
 *
 * Clear/read times are remembered too, so importing the shade on a listener
 * reconnect does not resurrect badges for notifications the user already
 * cleared while they still sat in the shade.
 */
object NotificationStore {
    private const val PREFS = "hamstapp_notifications"
    private const val KEY = "unread"
    private const val KEY_CLEARED = "cleared"
    private const val KEY_CAPTURE = "capture_enabled"

    /** Hard cap per package; the oldest marks are dropped first. */
    private const val MAX_PER_PACKAGE = 199

    /** Safety valve so a badge an app never clears cannot live forever. */
    private const val MAX_AGE_MS = 30L * 24 * 60 * 60 * 1000

    /** One stored notification: when it arrived, its declared count and how
     *  many times it has been posted since it became unread. */
    private class Mark(val at: Long, val declared: Int, val posts: Int)

    private var prefs: SharedPreferences? = null

    /** package -> (notification key -> mark) */
    private val unread = HashMap<String, MutableMap<String, Mark>>()

    /**
     * When each package last had all its marks cleared (launch from 囤囤 or
     * the manual badge clear). Still-active shade notifications posted at or
     * before that moment are not re-imported on reconnect.
     */
    private val clearedAt = HashMap<String, Long>()

    /** When each notification key was explicitly read (click / app cancel). */
    private val readKeys = HashMap<String, MutableMap<String, Long>>()

    /** Global moment of the last "clear all badges". */
    private var clearedAllAt = 0L

    /** Set by MainActivity to forward updates to the Dart channel. */
    @Volatile
    var sink: ((Map<String, Int>) -> Unit)? = null

    /** Diagnostics for the settings screen. */
    @Volatile
    var listenerConnected = false

    @Volatile
    var lastEventAt = 0L

    @Volatile
    var eventCount = 0L

    /** Recent events, newest last; flushed to the log when it is switched on
     *  so the history right before is not lost. */
    private const val MAX_EVENTS = 50

    /** One buffered line, with the log module it belongs to. */
    private class LogEvent(val module: String, val level: String, val line: String)

    private val events = ArrayDeque<LogEvent>()

    /** Set by MainActivity to forward log lines to Dart (module, level, text). */
    @Volatile
    var logSink: ((String, String, String) -> Unit)? = null

    /** Whether the user turned the in-app log on. */
    @Volatile
    var loggingEnabled = false

    /** Mirrors the Flutter "Capture notifications" master switch. While off,
     *  new posts are not recorded and the shade is not imported on connect. */
    @Volatile
    var captureEnabled = false

    fun noteConnected(connected: Boolean) {
        listenerConnected = connected
    }

    fun noteEvent() {
        lastEventAt = System.currentTimeMillis()
        eventCount++
    }

    /**
     * Buffers one line and, when the in-app log is on, forwards it to Dart.
     *
     * [module] selects the log viewer's filter: notification events keep the
     * default, other native features (a web app window) name their own.
     */
    fun addEvent(
        line: String,
        level: String = "info",
        module: String = "notifications",
    ) {
        events.addLast(LogEvent(module, level, line))
        while (events.size > MAX_EVENTS) events.removeFirst()
        if (loggingEnabled) logSink?.invoke(module, level, line)
    }

    /** Re-sends the buffered events; called right after logging is switched on. */
    fun flushEvents() {
        if (!loggingEnabled) return
        events.toList().forEach { logSink?.invoke(it.module, it.level, it.line) }
    }

    @Synchronized
    fun init(context: Context) {
        if (prefs != null) return
        val p = context.applicationContext
            .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        prefs = p
        captureEnabled = p.getBoolean(KEY_CAPTURE, false)
        load(p)
        loadCleared(p)
    }

    @Synchronized
    fun setCaptureEnabled(context: Context, enabled: Boolean) {
        init(context)
        captureEnabled = enabled
        prefs?.edit()?.putBoolean(KEY_CAPTURE, enabled)?.apply()
    }

    /**
     * Unread count per package.
     *
     * Each notification contributes its declared `messageCount`
     * ([android.app.Notification.getNumber], e.g. "5 unread messages"). Apps
     * that declare nothing (QQ does this) instead contribute **how many times
     * they reposted that notification** while it stayed unread — chat apps push
     * a fresh post per message, which is exactly how the vendor launchers end up
     * with a count. A key posted once is worth 1.
     */
    @Synchronized
    fun counts(): Map<String, Int> {
        val out = HashMap<String, Int>(unread.size)
        unread.forEach { (pkg, marks) ->
            if (marks.isEmpty()) return@forEach
            var total = 0
            marks.values.forEach { total += if (it.declared > 0) it.declared else it.posts }
            if (total > 0) out[pkg] = total
        }
        return out
    }

    @Synchronized
    fun markUnread(pkg: String, key: String, at: Long, declared: Int) {
        val marks = unread.getOrPut(pkg) { HashMap() }
        val existing = marks[key]
        // A newer declared count replaces the old one (a chat total can go
        // down after reading elsewhere); a post that declares nothing keeps it.
        val next = if (declared > 0) declared else existing?.declared ?: 0
        // The system reposts group summaries whenever their children change,
        // so a summary must stay worth one unread mark instead of growing on
        // every repost. Real notifications without a declared count still count
        // each repost (QQ-style message pushes).
        val posts = if (existing == null) {
            1
        } else if (declared == 0 && key.startsWith("#s:")) {
            existing.posts
        } else {
            existing.posts + 1
        }
        marks[key] = Mark(at, next, posts)
        // A fresh post is newer than any earlier "read" tombstone for this key.
        readKeys[pkg]?.let { tombstones ->
            tombstones.remove(key)
            if (tombstones.isEmpty()) readKeys.remove(pkg)
        }
        trim(pkg)
        persist()
    }

    /**
     * Whether an active notification was already cleared/read at [postedAt].
     * Used when importing the shade so a notification the user cleared (or
     * whose app they already opened) does not bring its badge back just
     * because the listener reconnected.
     */
    @Synchronized
    fun wasRead(pkg: String, key: String, postedAt: Long): Boolean {
        if (postedAt <= 0L) return false
        val cleared = maxOf(
            clearedAllAt,
            clearedAt[pkg] ?: 0L,
            readKeys[pkg]?.get(key) ?: 0L,
        )
        return cleared > 0L && postedAt <= cleared
    }

    /**
     * [markUnread] for many entries, persisting once. Used when importing the
     * shade: it does not bump [Mark.posts], so re-importing on every reconnect
     * cannot inflate the count.
     */
    @Synchronized
    fun markUnreadAll(entries: List<UnreadEntry>) {
        if (entries.isEmpty()) return
        val touched = HashSet<String>()
        entries.forEach { entry ->
            val marks = unread.getOrPut(entry.pkg) { HashMap() }
            val existing = marks[entry.key]
            val next = if (entry.declared > 0) entry.declared else existing?.declared ?: 0
            marks[entry.key] = if (existing == null) {
                Mark(entry.at, next, 1)
            } else {
                Mark(entry.at, next, existing.posts)
            }
            touched.add(entry.pkg)
        }
        touched.forEach { trim(it) }
        persist()
    }

    @Synchronized
    fun markRead(pkg: String, key: String) {
        val now = System.currentTimeMillis()
        unread[pkg]?.let { marks ->
            if (marks.remove(key) != null && marks.isEmpty()) unread.remove(pkg)
        }
        // Keep a tombstone even when no mark was stored: the notification may
        // still sit in the shade (autoCancel off) and must not reappear when
        // the listener reconnects.
        val tombstones = readKeys.getOrPut(pkg) { HashMap() }
        tombstones[key] = now
        if (tombstones.size > MAX_PER_PACKAGE) {
            tombstones.entries
                .sortedBy { it.value }
                .take(tombstones.size - MAX_PER_PACKAGE)
                .forEach { tombstones.remove(it.key) }
        }
        persist()
    }

    @Synchronized
    fun markAllRead(pkg: String) {
        unread.remove(pkg)
        readKeys.remove(pkg)
        clearedAt[pkg] = System.currentTimeMillis()
        persist()
    }

    /** Drops every unread mark (the user asked to clear all badges). */
    @Synchronized
    fun clearAll() {
        unread.clear()
        clearedAt.clear()
        readKeys.clear()
        clearedAllAt = System.currentTimeMillis()
        persist()
    }

    /** Pushes the current counts to Dart (no-op when no engine is attached). */
    fun emit() {
        sink?.invoke(counts())
    }

    private fun trim(pkg: String) {
        val marks = unread[pkg] ?: return
        if (marks.size <= MAX_PER_PACKAGE) return
        marks.entries
            .sortedBy { it.value.at }
            .take(marks.size - MAX_PER_PACKAGE)
            .forEach { marks.remove(it.key) }
    }

    private fun load(p: SharedPreferences) {
        val raw = p.getString(KEY, null) ?: return
        val now = System.currentTimeMillis()
        runCatching {
            val root = JSONObject(raw)
            root.keys().forEach { pkg ->
                val obj = root.optJSONObject(pkg) ?: return@forEach
                val marks = LinkedHashMap<String, Mark>()
                obj.keys().forEach { k ->
                    val (at, declared, posts) = readMark(obj, k)
                    if (at <= 0 || now - at > MAX_AGE_MS) return@forEach
                    // Older builds prefixed real notifications with their
                    // group (`#g:<group>|<key>`); grouping can change, so the
                    // mark now lives under the stable system key alone.
                    val key = migrateLegacyKey(pkg, k)
                    if (key == "#s:") return@forEach
                    val mark = Mark(at, declared, posts)
                    val existing = marks[key]
                    if (existing == null || mark.at > existing.at) marks[key] = mark
                }
                if (marks.isEmpty()) return@forEach
                unread[pkg] = if (marks.size > MAX_PER_PACKAGE) {
                    HashMap(
                        marks.entries
                            .sortedByDescending { it.value.at }
                            .take(MAX_PER_PACKAGE)
                            .associate { it.key to it.value },
                    )
                } else {
                    HashMap(marks)
                }
            }
        }
    }

    private fun loadCleared(p: SharedPreferences) {
        val raw = p.getString(KEY_CLEARED, null) ?: return
        val now = System.currentTimeMillis()
        runCatching {
            val root = JSONObject(raw)
            val all = root.optLong("all", 0L)
            if (all > 0 && now - all <= MAX_AGE_MS) clearedAllAt = all
            root.optJSONObject("pkgs")?.let { pkgs ->
                pkgs.keys().forEach { pkg ->
                    val at = pkgs.optLong(pkg, 0L)
                    if (at > 0 && now - at <= MAX_AGE_MS) clearedAt[pkg] = at
                }
            }
            root.optJSONObject("keys")?.let { keys ->
                keys.keys().forEach { pkg ->
                    val obj = keys.optJSONObject(pkg) ?: return@forEach
                    val marks = HashMap<String, Long>()
                    obj.keys().forEach { key ->
                        val at = obj.optLong(key, 0L)
                        if (at > 0 && now - at <= MAX_AGE_MS) marks[key] = at
                    }
                    if (marks.isNotEmpty()) readKeys[pkg] = marks
                }
            }
        }
    }

    /** Strips the old `#g:<groupKey>|` prefix from a stored notification key. */
    private fun migrateLegacyKey(pkg: String, key: String): String {
        if (!key.startsWith("#g:")) return key
        // Ungrouped notifications had an empty group: `#g:|<key>`.
        if (key.startsWith("#g:|")) return key.substring(4)
        val marker = "|$pkg|"
        val first = key.indexOf(marker)
        if (first < 0) return key
        val second = key.indexOf(marker, first + marker.length)
        if (second < 0) return key
        val start = key.lastIndexOf('|', second - 1) + 1
        if (start <= 0 || start >= key.length) return key
        return key.substring(start)
    }

    /** Reads one mark, tolerating the older `key -> timestamp` format. */
    private fun readMark(obj: JSONObject, key: String): Triple<Long, Int, Int> {
        val array = obj.optJSONArray(key)
        if (array is JSONArray && array.length() >= 1) {
            val at = array.optLong(0, 0L)
            val declared = if (array.length() >= 2) array.optInt(1, 0) else 0
            val posts = if (array.length() >= 3) array.optInt(2, 1) else 1
            return Triple(at, declared.coerceAtLeast(0), posts.coerceAtLeast(1))
        }
        return Triple(obj.optLong(key, 0L), 0, 1)
    }

    private fun persist() {
        val p = prefs ?: return
        runCatching {
            val root = JSONObject()
            unread.forEach { (pkg, marks) ->
                if (marks.isEmpty()) return@forEach
                val obj = JSONObject()
                marks.forEach { (key, mark) ->
                    obj.put(key, JSONArray().put(mark.at).put(mark.declared).put(mark.posts))
                }
                root.put(pkg, obj)
            }
            val cleared = JSONObject()
            if (clearedAllAt > 0L) cleared.put("all", clearedAllAt)
            val pkgs = JSONObject()
            clearedAt.forEach { (pkg, at) -> pkgs.put(pkg, at) }
            cleared.put("pkgs", pkgs)
            val keys = JSONObject()
            readKeys.forEach { (pkg, marks) ->
                if (marks.isEmpty()) return@forEach
                val obj = JSONObject()
                marks.forEach { (key, at) -> obj.put(key, at) }
                keys.put(pkg, obj)
            }
            cleared.put("keys", keys)
            p.edit()
                .putString(KEY, root.toString())
                .putString(KEY_CLEARED, cleared.toString())
                .apply()
        }
    }
}
