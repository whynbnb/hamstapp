import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/native_apps.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/treemap.dart';
import '../widgets/app_icon.dart';
import 'app_detail_screen.dart';

/// Storage ranking and treemap. APK file sizes remain available without the
/// usage-access grant that Android requires for other apps' full storage stats.
class StorageUsageScreen extends StatefulWidget {
  const StorageUsageScreen({super.key});

  @override
  State<StorageUsageScreen> createState() => _StorageUsageScreenState();
}

class _StorageUsageScreenState extends State<StorageUsageScreen>
    with WidgetsBindingObserver {
  StorageRanking? _ranking;
  bool _loading = true;
  bool _showMap = false;
  bool _preferApkOnly = false;
  bool _needsPermission = false;
  bool _unsupported = false;
  int _hiddenLargest = 0;
  bool get _apkOnly => _preferApkOnly || _needsPermission || _unsupported;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from the system's "usage access" screen: read again, so the
    // freshly granted permission takes effect without a manual refresh.
    if (state == AppLifecycleState.resumed && _needsPermission && !_loading) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    var ranking = await NativeApps.storageRanking(apkOnly: _preferApkOnly);
    final unsupported = !_preferApkOnly && ranking.unsupported;
    final needsPermission =
        !_preferApkOnly && !ranking.failed && !ranking.permitted;
    if (unsupported || needsPermission) {
      ranking = await NativeApps.storageRanking(apkOnly: true);
    }
    if (!mounted) return;
    setState(() {
      _ranking = ranking;
      _needsPermission = needsPermission;
      _unsupported = unsupported;
      _hiddenLargest = 0;
      _loading = false;
    });
  }

  Future<void> _openPermission() async {
    await NativeApps.openUsageAccessSettings();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(context.strings.t('开启后回到这里会自动重新读取'))),
      );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final state = context.watch<AppState>();
    final ranking = _ranking;
    final entries = ranking?.entries ?? const <StorageRankEntry>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          s.t('应用占用'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: s.t(_showMap ? '切换为列表' : '体积地图'),
            icon: Icon(
              _showMap ? Icons.view_list_outlined : Icons.dashboard_outlined,
            ),
            onPressed: () => setState(() => _showMap = !_showMap),
          ),
          IconButton(
            tooltip: s.t('重新统计'),
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _needsPermission && entries.isEmpty
          ? _permissionHint(s)
          : ranking == null || entries.isEmpty || ranking.failed
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  s.t(
                    ranking?.failed == true
                        ? '读取应用占用失败，请重新统计'
                        : '没有读到任何应用的占用数据',
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        children: [
                          Text(
                            s.t('{n} 个应用共 {size}（不含系统组件）', {
                              'n': entries.length,
                              'size': Fmt.storage(ranking.totalBytes),
                            }),
                          ),
                          if (_needsPermission)
                            TextButton(
                              onPressed: _openPermission,
                              child: Text(s.t('查看完整占用')),
                            )
                          else if (!_unsupported)
                            PopupMenuButton<bool>(
                              tooltip: s.t('统计口径'),
                              initialValue: _apkOnly,
                              onSelected: (apkOnly) {
                                if (_preferApkOnly == apkOnly) return;
                                _preferApkOnly = apkOnly;
                                _load();
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: false,
                                  child: Text(s.t('总占用')),
                                ),
                                PopupMenuItem(
                                  value: true,
                                  child: Text(s.t('仅 APK 文件')),
                                ),
                              ],
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Text(
                                  '${s.t(_apkOnly ? '仅 APK 文件' : '总占用')} ▾',
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (_needsPermission || _unsupported)
                        Text(s.t('仅 APK 文件（含分包），不含应用数据和缓存')),
                      if (ranking.unavailable > 0)
                        Text(
                          s.t('另有 {n} 个应用未读到大小', {'n': ranking.unavailable}),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: _showMap
                      ? _mapView(context, state, entries)
                      : _list(s, state, entries),
                ),
              ],
            ),
    );
  }

  Widget _mapView(
    BuildContext context,
    AppState state,
    List<StorageRankEntry> entries,
  ) {
    final s = context.strings;
    final shown = entries.skip(_hiddenLargest).toList();
    final total = shown.fold<int>(0, (sum, e) => sum + e.totalBytes);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(s.t('已隐藏最大的 {n} 个', {'n': _hiddenLargest})),
              IconButton(
                tooltip: s.t('少隐藏 5 个'),
                icon: const Icon(Icons.remove),
                onPressed: _hiddenLargest == 0
                    ? null
                    : () => setState(() {
                        _hiddenLargest = (_hiddenLargest - 5).clamp(
                          0,
                          entries.length - 1,
                        );
                      }),
              ),
              IconButton(
                tooltip: s.t('多隐藏 5 个'),
                icon: const Icon(Icons.add),
                onPressed: _hiddenLargest >= entries.length - 1
                    ? null
                    : () => setState(() {
                        _hiddenLargest = (_hiddenLargest + 5).clamp(
                          0,
                          entries.length - 1,
                        );
                      }),
              ),
              if (_hiddenLargest > 0) ...[
                TextButton(
                  onPressed: () => setState(() => _hiddenLargest = 0),
                  child: Text(s.t('重置')),
                ),
                Text(s.t('地图合计 {size}', {'size': Fmt.storage(total)})),
              ],
            ],
          ),
        ),
        Expanded(child: _map(context, state, shown, total)),
      ],
    );
  }

  Widget _list(
    AppStrings s,
    AppState state,
    List<StorageRankEntry> entries, {
    ScrollController? controller,
  }) => ListView.builder(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
    controller: controller,
    itemCount: entries.length,
    itemBuilder: (_, i) => _row(s, state, entries[i], entries.first.totalBytes),
  );

  String _name(AppState state, StorageRankEntry e) =>
      state.appByPackage(e.packageName) == null
      ? e.appName
      : state.displayNameFor(e.packageName);

  void _openDetail(StorageRankEntry e) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => AppDetailScreen(packageName: e.packageName),
    ),
  );

  String _breakdownText(AppStrings s, StorageRankEntry e) => _apkOnly
      ? s.t('仅 APK 文件（含分包），不含应用数据和缓存')
      : s.t('本体 {apk} · 数据 {data} · 缓存 {cache}', {
          'apk': Fmt.storage(e.apkBytes),
          'data': Fmt.storage(e.dataBytes),
          'cache': Fmt.storage(e.cacheBytes),
        });

  void _showApp(BuildContext context, AppState state, StorageRankEntry entry) {
    final s = context.strings;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: AppIcon(
                  packageName: entry.packageName,
                  label: _name(state, entry),
                ),
                title: Text(_name(state, entry)),
                subtitle: Text(
                  '${entry.packageName}\n${Fmt.storage(entry.totalBytes)}\n${_breakdownText(s, entry)}',
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => NativeApps.openAppInfo(entry.packageName),
                    child: Text(s.t('去清理')),
                  ),
                  FilledButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openDetail(entry);
                    },
                    child: Text(s.t('应用详情')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _map(
    BuildContext context,
    AppState state,
    List<StorageRankEntry> entries,
    int total,
  ) {
    final s = context.strings;
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 2, 12, 12),
      child: LayoutBuilder(
        builder: (ctx, constraints) {
          final bounds = Offset.zero & constraints.biggest;
          if (bounds.isEmpty) return const SizedBox.shrink();
          final area = bounds.width * bounds.height;
          // Aggregate tail cells that would be too small to tap or label.
          final count = entries
              .take(80)
              .takeWhile((e) => e.totalBytes / total * area >= 900)
              .length;
          final shown = entries.take(count).toList();
          final others = entries.skip(count).toList();
          final otherBytes = others.fold<int>(
            0,
            (sum, e) => sum + e.totalBytes,
          );
          final cells = layoutTreemap([
            for (final entry in shown) entry.totalBytes,
            if (others.isNotEmpty) otherBytes,
          ], bounds);
          return Stack(
            fit: StackFit.expand,
            children: [
              for (var i = 0; i < shown.length; i++)
                if (!cells[i].isEmpty)
                  _mapCell(
                    cells[i],
                    _name(state, shown[i]),
                    Fmt.storage(shown[i].totalBytes),
                    _mapColor(shown[i].packageName, scheme.brightness),
                    Colors.white,
                    () => _showApp(context, state, shown[i]),
                  ),
              if (others.isNotEmpty && !cells.last.isEmpty)
                _mapCell(
                  cells.last,
                  s.t('其他 {n} 个应用', {'n': others.length}),
                  Fmt.storage(otherBytes),
                  scheme.secondaryContainer,
                  scheme.onSecondaryContainer,
                  () => showModalBottomSheet<void>(
                    context: context,
                    useSafeArea: true,
                    isScrollControlled: true,
                    builder: (_) => DraggableScrollableSheet(
                      expand: false,
                      builder: (_, controller) =>
                          _list(s, state, others, controller: controller),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Color _mapColor(String packageName, Brightness brightness) {
    final hue = packageName.codeUnits.fold(
      0,
      (hash, c) => (hash * 31 + c) % 997,
    );
    return HSLColor.fromAHSL(
      1,
      hue * 360 / 997,
      0.45,
      brightness == Brightness.dark ? 0.33 : 0.35,
    ).toColor();
  }

  Widget _mapCell(
    Rect cell,
    String name,
    String size,
    Color background,
    Color text,
    VoidCallback onTap,
  ) {
    final showLabel = cell.width >= 52 && cell.height >= 36;
    return Positioned.fromRect(
      rect: cell,
      child: Semantics(
        button: true,
        label: '$name, $size',
        onTap: onTap,
        excludeSemantics: true,
        child: Padding(
          padding: EdgeInsets.all(cell.shortestSide < 5 ? 0 : 1),
          child: Material(
            color: background,
            borderRadius: BorderRadius.circular(6),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: showLabel
                  ? Padding(
                      padding: const EdgeInsets.all(4),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                            width: cell.width - 10,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: text,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  size,
                                  maxLines: 1,
                                  style: TextStyle(color: text, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }

  Widget _permissionHint(AppStrings s) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.pie_chart_outline, size: 56, color: scheme.primary),
            const SizedBox(height: 14),
            Text(
              s.t('需要「使用情况访问」'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              s.t(
                '系统只允许被授权的应用读取其它应用的数据与缓存占用。'
                '在接下来的系统设置里找到「囤囤」，打开「允许使用情况访问」。',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _openPermission,
              icon: const Icon(Icons.settings_outlined),
              label: Text(s.t('去开启')),
            ),
            const SizedBox(height: 6),
            TextButton(onPressed: _load, child: Text(s.t('已开启，重新读取'))),
          ],
        ),
      ),
    );
  }

  Widget _row(AppStrings s, AppState state, StorageRankEntry e, int max) {
    final scheme = Theme.of(context).colorScheme;
    // Prefer the user's own name for the app; fall back to the name the system
    // reported when the app is not in the (possibly unscanned) list.
    final name = _name(state, e);
    return Card(
      elevation: 0,
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openDetail(e),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: [
              AppIcon(
                packageName: e.packageName,
                label: name,
                size: 42,
                showNotificationBadge: false,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          Fmt.storage(e.totalBytes),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _breakdownBar(e, max),
                    const SizedBox(height: 6),
                    Text(
                      _apkOnly ? s.t('APK 文件') : _breakdownText(s, e),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: s.t('去清理'),
                icon: const Icon(Icons.cleaning_services_outlined, size: 20),
                onPressed: () => NativeApps.openAppInfo(e.packageName),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// APK / data / cache proportions of this app, relative to the biggest app on
  /// the list so the bars are comparable at a glance.
  Widget _breakdownBar(StorageRankEntry e, int max) {
    final scheme = Theme.of(context).colorScheme;
    final scale = max <= 0 ? 1.0 : e.totalBytes / max;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 7,
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: scale.clamp(0.02, 1.0).toDouble(),
          child: Row(
            children: [
              _segment(e.apkBytes, scheme.primary),
              _segment(e.dataBytes, scheme.tertiary),
              _segment(e.cacheBytes, scheme.outline),
            ],
          ),
        ),
      ),
    );
  }

  Widget _segment(int bytes, Color color) => Expanded(
    flex: bytes <= 0 ? 1 : bytes,
    child: ColoredBox(color: bytes <= 0 ? Colors.transparent : color),
  );
}
