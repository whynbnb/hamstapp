import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:hamstapp/l10n/app_strings.dart';
import 'package:hamstapp/models/app_info.dart';
import 'package:hamstapp/models/category.dart';
import 'package:hamstapp/screens/categories_tab.dart';
import 'package:hamstapp/screens/settings_screen.dart';
import 'package:hamstapp/services/storage.dart';
import 'package:hamstapp/state/app_state.dart';

class _MemStorage implements Storage {
  final Map<String, dynamic> _data = <String, dynamic>{};
  @override
  Future<dynamic> readJson(String name) async => _data[name];
  @override
  Future<void> writeJson(String name, dynamic data) async {
    _data[name] = data;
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

void main() {
  setUp(() => AppStrings.current = const AppStrings('zh'));

  test(
    'author category appears only when more than two author apps exist',
    () async {
      final state = AppState(_MemStorage())..initialized = true;
      expect(state.showAuthorCategory, isTrue);

      state.apps = [
        _ai('me.whynbnb.one', 'One'),
        _ai('me.whynbnb.two', 'Two'),
        _ai('com.other', 'Other'),
      ];
      expect(state.authorCategoryVisible, isFalse);
      expect(state.categoryTabCategories, isEmpty);

      state.apps = [...state.apps, _ai('me.whynbnb.three', 'Three')];
      expect(state.authorCategoryVisible, isTrue);
      final cats = state.categoryTabCategories;
      expect(cats.single.id, kAuthorCategoryId);
      expect(cats.single.name, '作者的软件');
      expect(cats.single.emoji, '🧑‍💻');
      expect(state.categoryAppCount(kAuthorCategoryId), 3);
      expect(
        state.appsInCategory(kAuthorCategoryId).map((a) => a.packageName),
        unorderedEquals([
          'me.whynbnb.one',
          'me.whynbnb.two',
          'me.whynbnb.three',
        ]),
      );
      expect(state.categoryById(kAuthorCategoryId)?.name, '作者的软件');

      await state.setShowAuthorCategory(false);
      expect(state.showAuthorCategory, isFalse);
      expect(state.authorCategoryVisible, isFalse);
      expect(state.categoryTabCategories, isEmpty);
      expect(state.settings['show_author_category'], isFalse);
    },
  );

  test('author category participates in count sorting but stays out of real categories', () async {
    final state = AppState(_MemStorage())..initialized = true;
    state.apps = [
      _ai('me.whynbnb.one', 'One'),
      _ai('me.whynbnb.two', 'Two'),
      _ai('me.whynbnb.three', 'Three'),
      _ai('com.other', 'Other'),
    ];
    final tools = await state.addCategory('工具');
    await state.updateMeta('com.other', categoryIds: [tools.id]);
    await state.setCategorySort(CategorySort.count);

    expect(state.categoryTabCategories.map((c) => c.id).toList(), [
      kAuthorCategoryId,
      tools.id,
    ]);
    expect(state.sortedCategories.map((c) => c.id).toList(), [tools.id]);
  });

  testWidgets('categories tab shows the author category and opens its apps', (
    tester,
  ) async {
    final state = AppState(_MemStorage())
      ..initialized = true
      ..apps = [
        _ai('me.whynbnb.one', 'One'),
        _ai('me.whynbnb.two', 'Two'),
        _ai('me.whynbnb.three', 'Three'),
        _ai('com.other', 'Other'),
      ];

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: Scaffold(
            body: Consumer<AppState>(
              builder: (_, s, _) => CategoriesTab(state: s),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('作者的软件'), findsOneWidget);
    expect(find.text('3 个应用'), findsOneWidget);

    await tester.tap(find.text('作者的软件'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(CategoryAppsScreen), findsOneWidget);
    expect(find.text('One'), findsOneWidget);
    expect(find.text('Two'), findsOneWidget);
    expect(find.text('Three'), findsOneWidget);
    expect(find.text('Other'), findsNothing);
    expect(find.byTooltip('添加应用到该分类'), findsNothing);

    await tester.tap(find.byTooltip('更多').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('应用详情'), findsWidgets);
    expect(find.text('移出分类'), findsNothing);
  });

  testWidgets('settings can turn off the author category', (tester) async {
    final state = AppState(_MemStorage())..initialized = true;
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final label = find.text('显示「作者的软件」分类');
    await tester.scrollUntilVisible(label, 300);
    await tester.pumpAndSettle();
    expect(find.text('分类页自动汇总 me.whynbnb.* 应用；超过 2 个时显示'), findsOneWidget);
    expect(state.showAuthorCategory, isTrue);

    await tester.tap(label);
    await tester.pumpAndSettle();
    expect(state.showAuthorCategory, isFalse);
  });
}
