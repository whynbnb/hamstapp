import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:hamstapp/models/app_info.dart';
import 'package:hamstapp/models/tile.dart';
import 'package:hamstapp/models/tile_page.dart';
import 'package:hamstapp/screens/app_detail_screen.dart';
import 'package:hamstapp/screens/quick_launch_screen.dart';
import 'package:hamstapp/services/storage.dart';
import 'package:hamstapp/state/app_state.dart';

class _MemStorage implements Storage {
  final Map<String, dynamic> data = <String, dynamic>{};
  @override
  Future<dynamic> readJson(String name) async => data[name];
  @override
  Future<void> writeJson(String name, dynamic value) async {
    data[name] = value;
  }
}

AppInfo _ai(String pkg, String name) => AppInfo(
  packageName: pkg,
  appName: name,
  versionName: '1',
  versionCode: 1,
  firstInstallTime: 0,
  lastUpdateTime: 0,
  isSystem: false,
  enabled: true,
  apkPath: '',
  sizeBytes: 0,
  targetSdk: 33,
  minSdk: 21,
  uid: 0,
);

AppState _state({AppGestureMode mode = AppGestureMode.tapLaunch}) =>
    AppState(_MemStorage())
      ..initialized = true
      ..apps = [_ai('com.a', 'A')]
      ..tilePages = [TilePage(id: 'p1', name: 'P1', createdAt: 0)]
      ..tiles = [
        Tile(
          id: 't1',
          packageName: 'com.a',
          pageId: 'p1',
          col: 0,
          row: 0,
          w: 2,
          h: 2,
        ),
      ]
      ..currentTilePageIndex = 0
      ..tileEditMode = false
      ..settings['app_gesture_mode'] = mode.name;

Future<void> _pump(WidgetTester tester, AppState state) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: const MaterialApp(home: QuickLaunchScreen()),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  test('app gesture mode defaults to tap launch and persists', () async {
    final storage = _MemStorage();
    final state = AppState(storage);
    expect(state.appGestureMode, AppGestureMode.tapLaunch);

    await state.setAppGestureMode(AppGestureMode.longPressLaunch);
    expect(state.appGestureMode, AppGestureMode.longPressLaunch);
    expect(storage.data['settings']['app_gesture_mode'], 'longPressLaunch');

    final restored = AppState(storage)
      ..settings.addAll((storage.data['settings'] as Map).cast());
    expect(restored.appGestureMode, AppGestureMode.longPressLaunch);
  });

  testWidgets('tap launch mode: tap launches, long press opens details', (
    tester,
  ) async {
    var launches = 0;
    const channel = MethodChannel('hamstapp/apps');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'launchApp') {
        launches++;
        return <String, dynamic>{'ok': true};
      }
      if (call.method == 'getLaunchActivities') return <dynamic>[];
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final state = _state();
    await _pump(tester, state);
    await tester.tap(find.byKey(const ValueKey('t1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(launches, 1);
    expect(find.byType(AppDetailScreen), findsNothing);

    await tester.longPress(find.byKey(const ValueKey('t1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(AppDetailScreen), findsOneWidget);
  });

  testWidgets('long-press launch mode: tap opens details, long press launches', (
    tester,
  ) async {
    var launches = 0;
    const channel = MethodChannel('hamstapp/apps');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'launchApp') {
        launches++;
        return <String, dynamic>{'ok': true};
      }
      if (call.method == 'getLaunchActivities') return <dynamic>[];
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final state = _state(mode: AppGestureMode.longPressLaunch);
    await _pump(tester, state);
    await tester.longPress(find.byKey(const ValueKey('t1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(launches, 1);
    expect(find.byType(AppDetailScreen), findsNothing);

    await tester.tap(find.byKey(const ValueKey('t1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(AppDetailScreen), findsOneWidget);
  });
}
