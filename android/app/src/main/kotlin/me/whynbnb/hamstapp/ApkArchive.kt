package me.whynbnb.hamstapp

import java.io.File
import java.io.InputStream
import java.util.Locale
import java.util.zip.ZipEntry
import java.util.zip.ZipFile

private val dexName = Regex("classes\\d*\\.dex")
private val legacyStore = Regex("assemblies/assemblies(?:\\.[^/]+)?\\.blob")
private val elfStore = Regex("libassemblies(?:\\.[^/]+)?\\.blob\\.so")
private val reactLibs = setOf("libreactnative.so", "libreactnativejni.so", "libhermes.so")
private val unrealLibs = setOf("libue4.so", "libunreal.so")
private val dotnetLibs = setOf("libmonodroid.so", "libmonosgen-2.0.so", "libmonosgen-2.0-android.so", "libcoreclr.so", "libmonodroid_bundle_app.so")

/** Read ZIP metadata once. Only the interactive analyzer requests per-file details. */
internal fun inspectApkArchive(file: File, detailed: Boolean): Map<String, Any?> = ZipFile(file).use { zip ->
    val files = ArrayList<List<Any>>()
    val libraries = ArrayList<List<Any>>()
    val technologies = linkedMapOf<String, LinkedHashSet<String>>()
    val abis = sortedSetOf<String>()
    val dexEntries = ArrayList<ZipEntry>()
    var uncompressed = 0L
    var compressed = 0L
    var dexCount = 0
    var dexBytes = 0L
    var nativeLibCount = 0
    var hasArsc = false
    var hasManifest = false
    var hasV1Signature = false
    var filesOmitted = 0
    var pathChars = 0L
    var libraryProbes = 0
    var librariesOmitted = 0
    var libraryPathChars = 0L
    var storeProbes = 0

    fun signal(name: String, evidence: String) {
        val samples = technologies.getOrPut(name) { linkedSetOf() }
        if (samples.size < 4) samples.add(if (evidence.length <= 1024) evidence else evidence.take(1021) + "…")
    }

    val entries = zip.entries()
    while (entries.hasMoreElements()) {
        val entry = entries.nextElement()
        if (entry.isDirectory) continue
        val packed = entry.compressedSize.coerceAtLeast(0L)
        val unpacked = entry.size.coerceAtLeast(0L)
        uncompressed = Math.addExact(uncompressed, unpacked)
        compressed = Math.addExact(compressed, packed)
        val path = entry.name
        val lower = path.lowercase(Locale.ROOT)
        val name = lower.substringAfterLast('/')
        val abi = if (lower.startsWith("lib/") && lower.endsWith(".so")) {
            lower.substring(4).substringBefore('/', "").takeIf { it.isNotEmpty() && lower.count { c -> c == '/' } == 2 }
        } else null
        val manifest = lower == "assemblies/assemblies.manifest"
        val store = (lower.startsWith("assemblies/") && legacyStore.matches(lower)) ||
            (abi != null && (name == "libassembly-store.so" || elfStore.matches(name)))
        val wrappedDll = abi != null && name.endsWith(".dll.so") && !name.startsWith("libaot-")
        val aot = abi != null && name.startsWith("libaot-") && name.endsWith(".dll.so")
        val dll = name.endsWith(".dll")
        if (abi != null) {
            abis.add(abi)
            if (!store && !wrappedDll) nativeLibCount++
        }
        if (dexName.matches(lower)) {
            dexCount++
            dexBytes += unpacked
            if (detailed && dexEntries.size < 64) dexEntries.add(entry)
        }
        if (path == "resources.arsc") hasArsc = true
        if (path == "AndroidManifest.xml") hasManifest = true
        if (lower.startsWith("meta-inf/") && (name.endsWith(".rsa") || name.endsWith(".dsa") || name.endsWith(".ec"))) {
            hasV1Signature = true
        }
        if (!detailed) continue

        if (files.size < 60_000 && pathChars + path.length <= 4_000_000L) {
            files.add(listOf(path, packed, unpacked, entry.method))
            pathChars += path.length
        } else {
            filesOmitted++
        }
        if (name.endsWith(".so") || dll || store || manifest) {
            if (libraries.size < 12_000 && libraryPathChars + path.length <= 1_000_000L) {
                val kind = when {
                    store -> "store"
                    manifest -> "index"
                    wrappedDll -> "wrapped"
                    aot -> "aot"
                    dll -> "dll"
                    abi == null -> "embedded"
                    else -> "native"
                }
                val canProbe = libraryProbes < 4096
                if (canProbe) libraryProbes++
                val format = if (canProbe && !manifest) detectLibraryFormat(zip, entry, kind) else ""
                val assemblies = if ((store || manifest) && storeProbes < 16) {
                    storeProbes++
                    readAssemblyIndex(zip, entry, manifest)
                } else emptyList()
                libraries.add(listOf(path, packed, unpacked, abi ?: "", kind, format, assemblies))
                if (format in managedFormats) signal(".NET / Mono", path)
                for (assembly in assemblies) {
                    val assemblyName = assembly[0] as String
                    managedTechnology(assemblyName)?.let { signal(it, "$path: $assemblyName") }
                }
                if (dll || wrappedDll || aot) managedTechnology(name)?.let { signal(it, path) }
                libraryPathChars += path.length
            } else {
                librariesOmitted++
            }
        }

        when {
            (abi != null && name == "libflutter.so") || lower.startsWith("assets/flutter_assets/") -> signal("Flutter", path)
            (abi != null && name in reactLibs) || lower == "assets/index.android.bundle" -> signal("React Native", path)
            (abi != null && name == "libil2cpp.so") || lower == "assets/bin/data/managed/metadata/global-metadata.dat" -> {
                signal("Unity", path)
                signal("Unity IL2CPP", path)
            }
            (abi != null && name == "libunity.so") || lower.startsWith("assets/bin/data/managed/") -> signal("Unity", path)
            abi != null && name.startsWith("libgodot_android") -> signal("Godot", path)
            abi != null && name in unrealLibs -> signal("Unreal Engine", path)
            (abi != null && name in dotnetLibs) ||
                store || wrappedDll || aot -> signal(".NET / Mono", path)
            lower == "assets/capacitor.config.json" -> signal("Capacitor", path)
            lower == "assets/www/cordova.js" -> signal("Cordova", path)
            abi != null && name.startsWith("libqt") && "core" in name -> signal("Qt", path)
            lower.startsWith("meta-inf/") && name.endsWith(".kotlin_module") -> signal("Kotlin", path)
            lower.startsWith("meta-inf/androidx.") && lower.endsWith(".version") -> {
                signal("AndroidX", path)
                if (lower.startsWith("meta-inf/androidx.compose.")) signal("Jetpack Compose", path)
            }
        }
    }

    require(compressed <= file.length()) { "ZIP entry sizes exceed the APK size" }
    var dexScanLimited = dexCount > dexEntries.size
    if (detailed) {
        // Only examine DEX class definitions, not arbitrary strings or bytecode.
        // Cap sampled input across the APK to keep memory and work predictable.
        var budget = 64 * 1024 * 1024L
        for (entry in dexEntries) {
            if (entry.size !in 112..minOf(budget, 16 * 1024 * 1024L)) {
                dexScanLimited = true
                continue
            }
            budget -= entry.size
            val scanned = readPrefix(zip, entry, entry.size.toInt())?.let { bytes ->
                dexSignals(bytes) { technology, descriptor -> signal(technology, "${entry.name}: $descriptor") }
            } ?: false
            if (!scanned) dexScanLimited = true
        }
    }

    buildMap {
        put("abis", abis.toList())
        put("nativeLibCount", nativeLibCount)
        put("dexCount", dexCount)
        put("dexBytes", dexBytes)
        put("apkEntryCount", zip.size())
        put("apkUncompressedBytes", uncompressed)
        put("apkCompressedBytes", compressed)
        put("hasResourcesArsc", hasArsc)
        put("hasManifest", hasManifest)
        put("hasV1Signature", hasV1Signature)
        if (detailed) {
            put("archiveFiles", files)
            put("filesOmitted", filesOmitted)
            put("libraries", libraries)
            put("librariesOmitted", librariesOmitted)
            put("technologies", technologies.mapValues { it.value.toList() })
            put("dexScanLimited", dexScanLimited)
        }
    }
}

private fun managedTechnology(name: String): String? {
    val simple = name.substringAfterLast('/').lowercase(Locale.ROOT)
        .removePrefix("libaot-").removePrefix("lib_").removePrefix("lib-")
        .removeSuffix(".so").removeSuffix(".dll")
    return when {
        simple.startsWith("microsoft.maui") -> ".NET MAUI"
        simple.startsWith("xamarin.forms") -> "Xamarin.Forms"
        simple.startsWith("avalonia.android") -> "Avalonia"
        simple == "mono.android" -> ".NET / Mono"
        simple == "assembly-csharp" || simple.startsWith("unityengine.") -> "Unity"
        else -> null
    }
}

private fun dexSignals(bytes: ByteArray, signal: (String, String) -> Unit): Boolean {
    if (bytes.size < 112 || bytes.u32(0) != 0x0a786564L || bytes.u32(32) != bytes.size.toLong() ||
        bytes.u32(36) != 112L || bytes.u32(40) != 0x12345678L) return false
    val strings = bytes.u32(56)
    val stringTable = bytes.u32(60)
    val types = bytes.u32(64)
    val typeTable = bytes.u32(68)
    val classes = bytes.u32(96)
    val classTable = bytes.u32(100)
    val end = bytes.size.toLong()
    if (stringTable + strings * 4 > end || typeTable + types * 4 > end || classTable + classes * 32 > end) return false

    val found = hashSetOf<String>()
    for (i in 0 until classes.toInt()) {
        val type = bytes.u32(classTable.toInt() + i * 32)
        if (type >= types) continue
        val string = bytes.u32((typeTable + type * 4).toInt())
        if (string >= strings) continue
        var start = bytes.u32((stringTable + string * 4).toInt()).toInt()
        if (start !in 0 until bytes.size) continue
        // Skip the ULEB128 UTF-16 length, then read at most one class descriptor.
        val lengthStart = start
        while (start < bytes.size && start - lengthStart < 5 && bytes[start] < 0) start++
        if (start >= bytes.size || start - lengthStart == 5) continue
        start++
        val rule = dexRules.firstOrNull { bytes.startsWithAscii(start, it.first) } ?: continue
        if (!found.add(rule.second)) continue
        var stop = start
        while (stop < bytes.size && stop - start < 240 && bytes[stop] != 0.toByte()) stop++
        signal(rule.second, String(bytes, start, stop - start, Charsets.UTF_8))
        if (found.size == dexTechnologyCount) break
    }
    return true
}

private val dexRules = listOf(
    "Lio/flutter/embedding/engine/FlutterEngine;" to "Flutter",
    "Lcom/facebook/react/ReactApplication;" to "React Native",
    "Lcom/unity3d/player/UnityPlayer;" to "Unity",
    "Lorg/godotengine/godot/Godot;" to "Godot",
    "Lcom/epicgames/unreal/GameActivity;" to "Unreal Engine",
    "Lcom/epicgames/ue4/GameActivity;" to "Unreal Engine",
    "Lcom/getcapacitor/BridgeActivity;" to "Capacitor",
    "Lorg/apache/cordova/CordovaActivity;" to "Cordova",
    "Lmono/android/Runtime;" to ".NET / Mono",
    "Lkotlin/Metadata;" to "Kotlin",
    "Lkotlin/jvm/internal/Intrinsics;" to "Kotlin",
    "Landroidx/compose/runtime/Composer;" to "Jetpack Compose",
    "Landroidx/room/RoomDatabase;" to "Room",
    "Lcom/google/firebase/FirebaseApp;" to "Firebase",
    "Lokhttp3/OkHttpClient;" to "OkHttp",
    "Lretrofit2/Retrofit;" to "Retrofit",
    "Landroidx/" to "AndroidX",
)
private val dexTechnologyCount = dexRules.map { it.second }.toSet().size
private val managedFormats = setOf("managed", "xalz", "xazs", "elf_managed", "elf_xalz", "elf_xazs")

private fun detectLibraryFormat(zip: ZipFile, entry: ZipEntry, kind: String): String {
    val limit = if (kind == "dll") 16 * 1024 else if (kind == "wrapped") 20 * 1024 else 64
    val bytes = readPrefix(zip, entry, minOf(entry.size, limit.toLong()).coerceAtLeast(0).toInt()) ?: return ""
    if (kind == "wrapped" && bytes.startsWithAscii(0, "\u007fELF")) {
        for (offset in 4..bytes.size - 4 step 4) {
            val payload = when {
                bytes.startsWithAscii(offset, "XALZ") -> "xalz"
                bytes.startsWithAscii(offset, "XAZS") -> "xazs"
                bytes.startsWithAscii(offset, "MZ") -> peFormat(bytes, offset)
                else -> ""
            }
            if (payload.isNotEmpty()) return "elf_$payload"
        }
        return "elf"
    }
    if (bytes.startsWithAscii(0, "XALZ")) return "xalz"
    if (bytes.startsWithAscii(0, "XAZS")) return "xazs"
    if (bytes.startsWithAscii(0, "XABA")) return "xaba"
    if (bytes.startsWithAscii(0, "\u007fELF")) return "elf"
    return if (bytes.startsWithAscii(0, "MZ")) peFormat(bytes, 0) else ""
}

private fun peFormat(bytes: ByteArray, offset: Int): String {
    if (bytes.size - offset < 64) return ""
    val pe = offset + bytes.u32(offset + 60)
    if (pe < offset + 64 || pe > bytes.size - 24 || !bytes.startsWithAscii(pe.toInt(), "PE\u0000\u0000")) return ""
    val start = pe.toInt() + 24
    val size = bytes.u16(start - 4)
    if (size < 2 || start + size > bytes.size) return "pe"
    val directories = when (bytes.u16(start)) {
        0x10b -> start + 96
        0x20b -> start + 112
        else -> return "pe"
    }
    val cli = directories + 14 * 8
    return if (cli + 8 <= start + size && bytes.u32(directories - 4) > 14 &&
        bytes.u32(cli) != 0L && bytes.u32(cli + 4) >= 72) "managed" else "pe"
}

internal fun readPrefix(zip: ZipFile, entry: ZipEntry, limit: Int): ByteArray? = runCatching {
    zip.getInputStream(entry).use { it.readPrefix(limit) }
}.getOrNull()

internal fun InputStream.readPrefix(limit: Int): ByteArray {
    val bytes = ByteArray(limit)
    var offset = 0
    while (offset < limit) {
        val count = read(bytes, offset, limit - offset)
        if (count <= 0) break
        offset += count
    }
    return if (offset == limit) bytes else bytes.copyOf(offset)
}

internal fun ByteArray.startsWithAscii(offset: Int, value: String): Boolean =
    offset >= 0 && offset <= size - value.length && value.indices.all { this[offset + it].toInt() == value[it].code }

internal fun ByteArray.u16(at: Int): Int = (this[at].toInt() and 255) or ((this[at + 1].toInt() and 255) shl 8)

internal fun ByteArray.u32(at: Int): Long = u16(at).toLong() or (u16(at + 2).toLong() shl 16)
