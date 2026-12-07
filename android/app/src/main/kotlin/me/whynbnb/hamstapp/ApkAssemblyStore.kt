package me.whynbnb.hamstapp

import java.util.zip.ZipEntry
import java.util.zip.ZipFile

private const val maxStoreIndex = 1024 * 1024
private val legacyFields = Regex("\\s+")

/** XABA v2/v3 index; also accepts the little-endian ELF wrappers used by .NET for Android.
 *  Only the leading metadata is read, never the assembly bodies. */
internal fun assemblyStoreIndex(bytes: ByteArray, entrySize: Long): List<List<Any>> {
    if (bytes.startsWithAscii(0, "XABA")) return parseIndex(bytes, 0, entrySize) ?: emptyList()
    if (bytes.size < 20 || !bytes.startsWithAscii(0, "\u007fELF") || bytes[5] != 1.toByte() || bytes.u16(16) != 3) {
        return emptyList()
    }
    // These wrappers place the payload near the front, usually on a page boundary.
    for (at in 4..minOf(bytes.size - 20, 256 * 1024) step 4) {
        if (!bytes.startsWithAscii(at, "XABA")) continue
        val rows = parseIndex(bytes, at, entrySize)
        if (rows != null) return rows
    }
    return emptyList()
}

private fun parseIndex(bytes: ByteArray, at: Int, entrySize: Long): List<List<Any>>? {
    if (bytes.size < at + 20) return null
    val version = bytes.u32(at + 4) and 0xffffL
    if (version != 2L && version != 3L) return null
    val count = bytes.u32(at + 8)
    val indexCount = bytes.u32(at + 12)
    val indexSize = bytes.u32(at + 16)
    if (count !in 1L..16_000L || indexCount !in count..count * 2 || indexSize % indexCount != 0L) return null
    if (indexSize / indexCount !in (if (version == 2L) setOf(8L, 12L) else setOf(9L, 13L))) return null
    val descriptors = at + 20L + indexSize
    val names = descriptors + count * 28
    val size = entrySize - at
    if (names + count * 5 > bytes.size || names - at >= size) return null
    var cursor = names.toInt()
    val rows = ArrayList<List<Any>>(count.toInt())
    var namesEnd = minOf(bytes.size.toLong(), entrySize)
    for (i in 0 until count.toInt()) {
        val descriptor = descriptors.toInt() + i * 28
        for (field in 4..20 step 8) {
            val offset = bytes.u32(descriptor + field)
            if (offset != 0L) namesEnd = minOf(namesEnd, at + offset)
        }
    }
    for (i in 0 until count.toInt()) {
        if (cursor + 4 > namesEnd) return null
        val length = bytes.u32(cursor)
        cursor += 4
        if (length !in 1L..1024L || cursor + length > namesEnd) return null
        val name = String(bytes, cursor, length.toInt(), Charsets.UTF_8)
        cursor += length.toInt()
        val descriptor = descriptors.toInt() + i * 28
        val offset = bytes.u32(descriptor + 4)
        val image = bytes.u32(descriptor + 8)
        if (image == 0L) continue // v3 can include assemblies that are not shipped.
        if (at + offset < namesEnd || offset + image > size || name.any { it.isISOControl() }) return null
        rows.add(listOf(name, image))
    }
    return rows
}

internal fun readAssemblyIndex(zip: ZipFile, entry: ZipEntry, legacy: Boolean): List<List<Any>> {
    val bytes = readPrefix(zip, entry, minOf(entry.size, maxStoreIndex.toLong()).coerceAtLeast(0).toInt()) ?: return emptyList()
    if (!legacy) return assemblyStoreIndex(bytes, entry.size)
    // The legacy name table is shipped as text; image sizes cannot be attributed from it alone.
    if (entry.size != bytes.size.toLong()) return emptyList()
    return bytes.toString(Charsets.UTF_8).lineSequence().drop(1).mapNotNull { line ->
        val fields = line.trim().split(legacyFields, limit = 5)
        val name = fields.getOrNull(4)?.takeIf { it.isNotBlank() && it.length <= 1024 && it.none(Char::isISOControl) }
        name?.let { listOf(it, -1L) }
    }.take(16_000).toList()
}
