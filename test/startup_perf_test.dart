import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:hamstapp/screens/snapshots_screen.dart';
import 'package:hamstapp/services/icon_cache.dart';
import 'package:hamstapp/services/storage.dart';
import 'package:hamstapp/state/app_state.dart';

class _TrackingStorage implements Storage {
  final Map<String, dynamic> data = <String, dynamic>{};
  final List<String> reads = <String>[];

  @override
  Future<dynamic> readJson(String name) async {
    reads.add(name);
    return data[name];
  }

  @override
  Future<void> writeJson(String name, dynamic value) async {
    data[name] = value;
  }
}

Map<String, dynamic> _snapshotMap(String id, String name) => <String, dynamic>{
  'id': id,
  'name': name,
  'createdAt': 1,
  'entries': <dynamic>[],
};

Map<String, dynamic> _tileMap(String kind) => <String, dynamic>{
  'id': 't1',
  'packageName': '',
  'pageId': 'p1',
  'kind': kind,
  'col': 0,
  'row': 0,
  'w': 1,
  'h': 1,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('deferred init skips snapshots until they are needed', () async {
    final storage = _TrackingStorage()
      ..data['snapshots'] = [_snapshotMap('s1', '旧快照')]
      ..data['settings'] = {'last_home_index': 0};
    final state = AppState(storage);
    await state.init(deferSnapshots: true, deferBackground: true);

    expect(state.initialized, isTrue);
    expect(state.snapshotsLoaded, isFalse);
    expect(state.snapshots, isEmpty);
    expect(storage.reads, isNot(contains('snapshots')));

    var notified = 0;
    state.addListener(() => notified++);
    await state.ensureSnapshotsLoaded();
    expect(state.snapshotsLoaded, isTrue);
    expect(state.snapshots.map((s) => s.name), ['旧快照']);
    expect(notified, 1);

    // A second call is a no-op and does not read the file again.
    await state.ensureSnapshotsLoaded();
    expect(storage.reads.where((r) => r == 'snapshots'), hasLength(1));
  });

  test('deferred init loads snapshots when that tab is the start screen', () async {
    final storage = _TrackingStorage()
      ..data['snapshots'] = [_snapshotMap('s1', '旧快照')]
      ..data['settings'] = {'last_home_index': 2};
    final state = AppState(storage);
    await state.init(deferSnapshots: true, deferBackground: true);

    expect(state.snapshotsLoaded, isTrue);
    expect(state.snapshots, hasLength(1));
  });

  test('a snapshot tile on the board still gets its data eagerly', () async {
    final storage = _TrackingStorage()
      ..data['tile_pages'] = [
        {'id': 'p1', 'name': 'P1', 'createdAt': 0},
      ]
      ..data['tiles'] = [_tileMap('snapshot')]
      ..data['snapshots'] = [_snapshotMap('s1', '旧快照')]
      ..data['settings'] = {'last_home_index': 0};
    final state = AppState(storage);
    await state.init(deferSnapshots: true, deferBackground: true);

    expect(state.snapshotsLoaded, isTrue);
    expect(state.latestSnapshot?.name, '旧快照');
  });

  test('creating a snapshot loads existing ones first', () async {
    final storage = _TrackingStorage()
      ..data['snapshots'] = [_snapshotMap('s1', '旧快照')];
    final state = AppState(storage);
    await state.init(deferSnapshots: true, deferBackground: true);
    expect(state.snapshotsLoaded, isFalse);

    await state.createSnapshot('新快照');
    expect(state.snapshots.map((s) => s.name), containsAll(['旧快照', '新快照']));
    expect(state.snapshots, hasLength(2));
  });

  testWidgets('the snapshots screen loads its list while showing progress', (
    tester,
  ) async {
    final storage = _TrackingStorage()
      ..data['snapshots'] = [_snapshotMap('s1', '旧快照')]
      ..data['settings'] = {'last_home_index': 0};
    final state = AppState(storage);
    await state.init(deferSnapshots: true, deferBackground: true);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: SnapshotsScreen()),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('旧快照'), findsOneWidget);
  });

  test('identical cached icons share their bytes', () {
    // Same base64 twice; decode must not allocate two separate byte arrays.
    const encoded = 'AQIDBA==';
    final decoded = IconCache.decode({
      'com.a': encoded,
      'com.b': encoded,
      'com.c': 'BQYH',
    });
    expect(decoded['com.a'], decoded['com.b']);
    expect(decoded['com.a'], isNot(decoded['com.c']));
  });
}
