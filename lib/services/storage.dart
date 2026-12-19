import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Simple JSON-file backed persistence inside the app documents directory.
class Storage {
  Storage._(this._dir) {
    final pointer = _pointer;
    if (!pointer.existsSync()) return;
    final saved = jsonDecode(pointer.readAsStringSync()) as Map;
    final directory = saved['dir'] as String;
    if (!RegExp(r'^restore-[a-zA-Z0-9_-]+$').hasMatch(directory)) {
      throw const FormatException('Invalid restore directory');
    }
    _generation = Directory('${_dir.path}/$directory');
    _generationKeys = (saved['keys'] as List).cast<String>().toSet();
  }

  /// Storage rooted at [dir]. The app always uses [instance]; this seam lets
  /// tests exercise the writer without the platform documents directory.
  factory Storage.at(Directory dir) => _DiskStorage(dir);

  final Directory _dir;
  Directory? _generation;
  Set<String> _generationKeys = {};
  File get _pointer => File('${_dir.path}/.restore');

  static Storage? _instance;

  /// Folder this app keeps its files in, under the platform documents
  /// directory. Public so code that only needs to look at the layout — the
  /// storage screen — does not have to guess it.
  static const String dirName = 'hamstapp';

  /// Stored file names (without `.json`) whose contents are pure caches: they
  /// can be deleted and are simply rebuilt, losing nothing the user made.
  static const String iconsFile = 'icons';
  static const String scanCacheFile = 'apps_cache_v2';

  static Future<Directory> _resolveDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/$dirName');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<Storage> instance() async {
    if (_instance != null) return _instance!;
    _instance ??= _DiskStorage(await _resolveDir());
    return _instance!;
  }

  /// Sizes of the stored files, keyed by name (without the `.json` suffix).
  ///
  /// Synchronous on purpose: it is a handful of tiny files, read only when the
  /// storage screen opens, and sync I/O keeps it usable off the platform
  /// directory lookup. Reports nothing when no instance has been created yet.
  static Map<String, int> fileSizes() {
    final storage = _instance;
    if (storage == null) return const <String, int>{};
    final out = <String, int>{};
    try {
      final names = {
        ...storage._generationKeys,
        for (final e in storage._dir.listSync())
          if (e is File && e.path.endsWith('.json'))
            e.uri.pathSegments.last.replaceFirst(RegExp(r'\.json$'), ''),
      };
      for (final name in names) {
        final file = storage._file(name);
        if (file.existsSync()) out[name] = file.lengthSync();
      }
    } catch (_) {
      // Measuring is advisory: a failure just reports nothing.
    }
    return out;
  }

  /// Deletes one stored file, for a cache the app can rebuild (never used for
  /// anything the user made from scratch).
  static Future<void> deleteFile(String name) async {
    final storage = _instance;
    if (storage == null) return;
    try {
      await storage._enqueue(name, (file) async {
        if (await file.exists()) await file.delete();
      });
    } catch (_) {
      // Nothing to delete, or the directory is unreachable.
    }
  }

  File _file(String name) {
    final dir = _generationKeys.contains(name) ? _generation! : _dir;
    return File('${dir.path}/$name.json');
  }

  /// Writes still running, one chain per file. App state is saved often (and
  /// sometimes from two places at once), so two writes must never interleave.
  final Map<String, Future<void>> _writes = <String, Future<void>>{};
  int _writeSeq = 0;
  Future<void>? _batch;

  Future<dynamic> readJson(String name) async {
    final file = _file(name);
    try {
      final content = await file.readAsString();
      if (content.trim().isEmpty) return null;
      return jsonDecode(content);
    } catch (_) {
      if (file.path != _file(name).path) return readJson(name);
      return null;
    }
  }

  /// Writes are queued per file and land atomically.
  ///
  /// The old version wrote to a shared `<name>.json.tmp` and deleted the real
  /// file before renaming, so two overlapping saves of the same document could
  /// delete it for good (next launch = defaults). Now each write gets its own
  /// temp file and `rename` replaces the target in one step; readers see
  /// either the previous document or the new one.
  Future<void> writeJson(String name, dynamic data) {
    return _enqueue(name, (file) => _writeNow(file, data));
  }

  Future<void> _enqueue(String name, Future<void> Function(File file) write) {
    final previous = _writes[name];
    final batch = _batch;
    final next = () async {
      if (previous != null) await previous.catchError((Object _) {});
      if (batch != null) await batch.catchError((Object _) {});
      await write(_file(name));
    }();
    _writes[name] = next;
    final cleanup = next.whenComplete(() {
      if (identical(_writes[name], next)) _writes.remove(name);
    });
    // The caller still sees [next]'s error; this copy only runs the cleanup.
    unawaited(cleanup.catchError((Object _) {}));
    return next;
  }

  /// Replaces several logical files at once. Production storage first writes
  /// a complete directory, then switches one pointer using atomic rename.
  static Future<void> replaceAll(
    Storage storage,
    Map<String, dynamic> files,
  ) async {
    if (storage is _DiskStorage) {
      await storage._replaceAll(files);
    } else {
      // In-memory storage implementations used by model tests.
      for (final entry in files.entries) {
        await storage.writeJson(entry.key, entry.value);
      }
    }
  }

  Future<void> _replaceAll(Map<String, dynamic> files) {
    final pending = <Future<void>>[..._writes.values, ?_batch];
    final next = () async {
      await Future.wait(pending.map((f) => f.catchError((Object _) {})));
      final dir = await _dir.createTemp('restore-');
      final oldDir = _generation;
      try {
        // Preserve any previously replaced files absent from this batch.
        for (final key in _generationKeys.difference(files.keys.toSet())) {
          final file = _file(key);
          if (await file.exists()) await file.copy('${dir.path}/$key.json');
        }
        for (final entry in files.entries) {
          await _writeNow(File('${dir.path}/${entry.key}.json'), entry.value);
        }
        final keys = {..._generationKeys, ...files.keys};
        await _writeNow(_pointer, {
          'dir': dir.uri.pathSegments.where((part) => part.isNotEmpty).last,
          'keys': keys.toList(),
        });
        _generation = dir;
        _generationKeys = keys;
      } catch (_) {
        await _removeGeneration(dir);
        rethrow;
      }
      if (oldDir != null) await _removeGeneration(oldDir);
    }();
    _batch = next;
    return next.whenComplete(() {
      if (identical(_batch, next)) _batch = null;
    });
  }

  Future<void> _removeGeneration(Directory dir) async {
    try {
      await dir.delete(recursive: true);
    } catch (_) {
      // A leftover unreferenced directory does not affect the active data.
    }
  }

  Future<void> _writeNow(File f, dynamic data) async {
    final tmp = File('${f.path}.${_writeSeq++}.tmp');
    try {
      await tmp.writeAsString(jsonEncode(data), flush: true);
      await tmp.rename(f.path);
    } catch (_) {
      // A failed write must not leave scratch files behind.
      try {
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {
        // Best effort.
      }
      rethrow;
    }
  }
}

/// Launch-time variant of [Storage.readJson]: small state files are read
/// directly on the calling isolate, which avoids the first async-I/O thread
/// wakeup (noticeably cheaper while the first frame waits). In-memory test
/// storages simply forward to their [Storage.readJson].
Future<dynamic> readJsonFast(Storage storage, String name) {
  if (storage is _DiskStorage) return storage._readJsonFast(name);
  return storage.readJson(name);
}

class _DiskStorage extends Storage {
  _DiskStorage(super.dir) : super._();

  Future<dynamic> _readJsonFast(String name) async {
    final file = _file(name);
    try {
      final content = file.readAsStringSync();
      if (content.trim().isEmpty) return null;
      return jsonDecode(content);
    } catch (_) {
      if (file.path != _file(name).path) return _readJsonFast(name);
      return null;
    }
  }
}
