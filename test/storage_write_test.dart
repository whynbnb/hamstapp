import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:hamstapp/services/storage.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('hamstapp_storage_');
  });

  tearDown(() async {
    try {
      await dir.delete(recursive: true);
    } catch (_) {
      // Best effort.
    }
  });

  test('overlapping saves of one file keep it readable and ordered', () async {
    final storage = Storage.at(dir);
    await Future.wait([
      for (var i = 0; i < 25; i++) storage.writeJson('settings', {'n': i}),
    ]);

    // The document exists, is valid JSON, and the last save won.
    final file = File('${dir.path}/settings.json');
    expect(file.existsSync(), isTrue);
    expect(jsonDecode(file.readAsStringSync()), {'n': 24});
    expect(await storage.readJson('settings'), {'n': 24});

    // No scratch files are left behind.
    final leftovers = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.tmp'))
        .toList();
    expect(leftovers, isEmpty);
  });

  test('a failing writer does not wedge later saves', () async {
    final storage = Storage.at(dir);
    final cyclic = <String, dynamic>{};
    cyclic['self'] = cyclic;
    await expectLater(
      storage.writeJson('bad', cyclic),
      throwsA(isA<JsonUnsupportedObjectError>()),
    );

    await storage.writeJson('bad', {'ok': true});
    expect(await storage.readJson('bad'), {'ok': true});
  });

  test('restore switches all files together and later writes follow it', () async {
    final storage = Storage.at(dir);
    await storage.writeJson('meta', {'old': true});
    await storage.writeJson('categories', ['old']);
    final cyclic = <String, dynamic>{};
    cyclic['self'] = cyclic;
    await expectLater(
      Storage.replaceAll(storage, {'meta': {'new': true}, 'categories': cyclic}),
      throwsA(isA<JsonUnsupportedObjectError>()),
    );
    expect(await Storage.at(dir).readJson('meta'), {'old': true});
    expect(await Storage.at(dir).readJson('categories'), ['old']);

    final restore = Storage.replaceAll(storage, {'meta': {}, 'categories': []});
    final save = storage.writeJson('meta', {'afterRestore': true});
    await Future.wait([restore, save]);
    final reopened = Storage.at(dir);
    expect(await reopened.readJson('meta'), {'afterRestore': true});
    expect(await reopened.readJson('categories'), isEmpty);
  });
}
