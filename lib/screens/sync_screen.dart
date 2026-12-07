import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/app_info.dart';
import '../models/remote_source.dart';
import '../services/remote_client.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/install_helper.dart';
import '../utils/search.dart';
import '../widgets/app_icon.dart';
import 'orphan_cache_screen.dart';
import 'apk_analyzer_screen.dart';
import 'remote_apk_detail_screen.dart';
import 'remote_source_screen.dart';

/// Remote APK sync: one tab per configured source (FTP / Samba / WebDAV),
/// recursive listing with one-tap install.
class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> with TickerProviderStateMixin {
  TabController? _tabs;

  /// Bumped when the cache is cleared so open tabs reload their cache view.
  int _cacheEpoch = 0;

  /// One key per source, so the refresh action can ask the visible tab to
  /// re-read its listing without touching the other tabs.
  final Map<String, GlobalKey<_SyncSourceTabState>> _tabKeys = {};

  GlobalKey<_SyncSourceTabState> _keyFor(String id) =>
      _tabKeys.putIfAbsent(id, () => GlobalKey<_SyncSourceTabState>());

  void _refreshActive(AppState state, List<RemoteSource> sources) {
    if (sources.isEmpty) return;
    final i = sources.indexWhere((s) => s.id == state.activeSyncSourceId);
    final id = (i < 0 ? sources.first : sources[i]).id;
    _tabKeys[id]?.currentState?.reload();
  }

  @override
  void dispose() {
    _tabs?.dispose();
    super.dispose();
  }

  TabController _controllerFor(AppState state, List<RemoteSource> sources) {
    final activeIndex = () {
      final i = sources.indexWhere((s) => s.id == state.activeSyncSourceId);
      return i < 0 ? 0 : i;
    }();
    if (_tabs == null || _tabs!.length != sources.length) {
      _tabs?.dispose();
      _tabs = TabController(
        length: sources.length,
        vsync: this,
        initialIndex: activeIndex,
      );
      _tabs!.addListener(() {
        if (!mounted || _tabs == null || _tabs!.indexIsChanging) return;
        final st = context.read<AppState>();
        final list = st.syncSources;
        final i = _tabs!.index;
        if (i >= 0 && i < list.length && st.activeSyncSourceId != list[i].id) {
          st.setActiveSyncSource(list[i].id);
        }
      });
    }
    return _tabs!;
  }

  Future<void> _openEditor(RemoteSource? source) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SyncSourceEditScreen(source: source)),
    );
  }

  Future<void> _confirmDelete(AppState state, RemoteSource source) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.strings.t('删除同步源')),
        content: Text(
          ctx.strings.t('确定删除「{name}」吗？', {'name': source.displayName}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.strings.t('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.strings.t('删除')),
          ),
        ],
      ),
    );
    if (ok == true) await state.removeSyncSource(source.id);
  }

  Future<void> _confirmClearCache() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.strings.t('清除下载缓存')),
        content: Text(ctx.strings.t('删除已缓存的 APK 与信息，下次安装会重新下载。')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.strings.t('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.strings.t('清除')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final freed = await RemoteClient.clearCache();
    if (!mounted) return;
    setState(() => _cacheEpoch++);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            context.strings.t('已清除缓存（{size}）', {'size': Fmt.size(freed)}),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final sources = state.syncSources;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          context.strings.t('同步'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (sources.isNotEmpty) ...[
            IconButton(
              tooltip: context.strings.t('刷新列表'),
              icon: const Icon(Icons.refresh),
              onPressed: () => _refreshActive(state, sources),
            ),
            PopupMenuButton<SyncSort>(
              tooltip: context.strings.t('排序方式'),
              icon: const Icon(Icons.sort),
              initialValue: state.syncSort,
              onSelected: state.setSyncSort,
              itemBuilder: (ctx) => [
                CheckedPopupMenuItem(
                  value: SyncSort.name,
                  checked: state.syncSort == SyncSort.name,
                  child: Text(ctx.strings.t('按名称')),
                ),
                CheckedPopupMenuItem(
                  value: SyncSort.modified,
                  checked: state.syncSort == SyncSort.modified,
                  child: Text(ctx.strings.t('按更新时间')),
                ),
              ],
            ),
          ],
          IconButton(
            tooltip: context.strings.t('新建同步源'),
            icon: const Icon(Icons.add),
            onPressed: () => _openEditor(null),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              final active = state.remoteSource;
              switch (v) {
                case 'analyze':
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ApkAnalyzerScreen(),
                    ),
                  );
                case 'orphans':
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const OrphanCacheScreen(),
                    ),
                  );
                case 'edit':
                  _openEditor(active);
                case 'delete':
                  _confirmDelete(state, active);
                case 'clear':
                  _confirmClearCache();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'analyze',
                child: ListTile(
                  leading: const Icon(Icons.manage_search),
                  title: Text(context.strings.t('APK 分析')),
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'orphans',
                child: ListTile(
                  leading: const Icon(Icons.inventory_2_outlined),
                  title: Text(context.strings.t('孤包列表')),
                ),
              ),
              if (sources.isNotEmpty) ...[
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: 'edit',
                  child: ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: Text(context.strings.t('编辑当前源')),
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: ListTile(
                    leading: const Icon(Icons.delete_outline),
                    title: Text(context.strings.t('删除当前源')),
                  ),
                ),
                PopupMenuItem(
                  value: 'clear',
                  child: ListTile(
                    leading: const Icon(Icons.cleaning_services_outlined),
                    title: Text(context.strings.t('清除下载缓存')),
                  ),
                ),
              ],
            ],
          ),
        ],
        bottom: sources.isEmpty
            ? null
            : TabBar(
                controller: _controllerFor(state, sources),
                isScrollable: true,
                tabs: [for (final s in sources) Tab(text: s.displayName)],
              ),
      ),
      body: sources.isEmpty
          ? _EmptySync(onAdd: () => _openEditor(null))
          : TabBarView(
              controller: _controllerFor(state, sources),
              children: [
                for (final s in sources)
                  _SyncSourceTab(
                    key: _keyFor(s.id),
                    source: s,
                    reloadToken: _cacheEpoch,
                  ),
              ],
            ),
    );
  }
}

class _EmptySync extends StatelessWidget {
  const _EmptySync({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_sync_outlined, size: 56),
            const SizedBox(height: 12),
            Text(
              context.strings.t('还没有同步源'),
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              context.strings.t(
                '添加局域网 / NAS 上的 FTP、Samba 或 WebDAV 目录，\n自动递归查找其中的 APK 并一键安装。',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: Text(context.strings.t('新建同步源')),
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncSourceTab extends StatefulWidget {
  const _SyncSourceTab({
    super.key,
    required this.source,
    this.reloadToken = 0,
  });
  final RemoteSource source;
  final int reloadToken;

  @override
  State<_SyncSourceTab> createState() => _SyncSourceTabState();
}

class _SyncSourceTabState extends State<_SyncSourceTab>
    with AutomaticKeepAliveClientMixin {
  List<Map<String, dynamic>> _files = [];
  Map<String, Map<String, dynamic>> _cache = {};
  int _cacheBytes = 0;
  bool _loading = true;
  String? _error;
  int _loadRequest = 0;
  final Set<String> _installing = {};
  final Map<String, double?> _progress = {};
  final Map<String, Uint8List?> _icons = {};

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _SyncSourceTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source.id != widget.source.id ||
        !oldWidget.source.sameRepository(widget.source) ||
        oldWidget.source.password != widget.source.password ||
        oldWidget.source.keepAllVersions != widget.source.keepAllVersions ||
        oldWidget.reloadToken != widget.reloadToken) {
      _icons.clear();
      _load();
    }
  }

  static int _cacheBytesOf(Map<String, Map<String, dynamic>> cache) => cache
      .values
      .fold(0, (sum, e) => sum + ((e['size'] as num?)?.toInt() ?? 0));

  static String _keyOf(Map<String, dynamic> f) =>
      (f['path'] as String?) ?? (f['name'] as String? ?? '');

  Future<void> _load() async {
    final request = ++_loadRequest;
    final source = widget.source;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final files = await RemoteClient.list(source);
      if (!mounted || request != _loadRequest) return;
      try {
        if (source.keepAllVersions) await RemoteClient.pruneCache(source, files);
      } catch (_) {}
      final cache = await RemoteClient.cacheIndex(source);
      if (!mounted || request != _loadRequest) return;
      setState(() {
        _files = files;
        _cache = cache;
        _cacheBytes = _cacheBytesOf(cache);
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _loadRequest) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  /// Downloads [f] (or reuses the cached copy unless [force]) while showing
  /// progress, then refreshes this entry's metadata/icon. Returns the local
  /// path, or rethrows on failure.
  Future<String> _downloadFile(Map<String, dynamic> f,
      {bool force = false}) async {
    final key = _keyOf(f);
    setState(() {
      _installing.add(key);
      _progress[key] = 0;
    });
    try {
      final local = await RemoteClient.download(
        widget.source,
        f,
        force: force,
        onProgress: (received, total) {
          if (!mounted || !_installing.contains(key)) return;
          setState(() {
            _progress[key] =
                total > 0 ? (received / total).clamp(0.0, 1.0) : null;
          });
        },
      );
      await _refreshCache();
      return local;
    } finally {
      if (mounted) {
        setState(() {
          _installing.remove(key);
          _progress.remove(key);
        });
      }
    }
  }

  Future<void> _install(Map<String, dynamic> f) async {
    final s = context.strings;
    try {
      final local = await _downloadFile(f);
      final outcome = await installLocalApk(local);
      switch (outcome) {
        case InstallOutcome.handedOff:
          _snack(s.t('已交给系统安装器：{path}', {'path': f['name']}));
        case InstallOutcome.permissionNeeded:
          _snack(s.t('请先允许「安装未知应用」，然后重试'));
        case InstallOutcome.failed:
          throw StateError(s.t('无法调起系统安装器'));
      }
    } catch (e) {
      _snack(s.t('安装失败：{error}', {'error': e}));
    }
  }

  /// Opens the detail page, then refreshes the cache view (the detail page can
  /// download, delete or replace cached copies).
  Future<void> _openDetail(Map<String, dynamic> f) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RemoteApkDetailScreen(
          source: widget.source,
          entry: f,
          siblings: _files,
        ),
      ),
    );
    await _refreshCache();
  }

  /// Downloads and parses an APK (without installing) so its full metadata
  /// and icon become visible in the list. [force] ignores any cached copy.
  Future<void> _fetchInfo(Map<String, dynamic> f, {bool force = false}) async {
    final s = context.strings;
    if (_installing.contains(_keyOf(f))) return;
    try {
      await _downloadFile(f, force: force);
      _snack(s.t('已获取 APK 信息'));
    } catch (e) {
      _snack(s.t('获取信息失败：{error}', {'error': e}));
    }
  }

  /// Drops the cached copy of a single APK; the next fetch downloads it again.
  Future<void> _deleteCache(Map<String, dynamic> f) async {
    final s = context.strings;
    final freed = await RemoteClient.deleteCache(widget.source, _keyOf(f));
    await _refreshCache();
    _snack(s.t('已删除该项缓存（{size}）', {'size': Fmt.size(freed)}));
  }

  /// Re-reads this source's listing on demand (the page's refresh button).
  /// Ignored while a load is already running, so a double tap cannot start
  /// two listings at once.
  Future<void> reload() => _loading ? Future<void>.value() : _load();

  Future<void> _refreshCache() async {
    final cache = await RemoteClient.cacheIndex(widget.source);
    if (!mounted) return;
    setState(() {
      _cache = cache;
      _cacheBytes = _cacheBytesOf(cache);
    });
  }

  Future<Uint8List?> _iconFor(String? path) async {
    if (path == null || path.isEmpty) return null;
    if (_icons.containsKey(path)) return _icons[path];
    try {
      final bytes = await File(path).readAsBytes();
      _icons[path] = bytes;
      return bytes;
    } catch (_) {
      _icons[path] = null;
      return null;
    }
  }

  /// The name a row shows (a nested file keeps its relative path).
  static String _rowName(Map<String, dynamic> f) {
    final name = f['name'] as String? ?? '';
    final rel = (f['rel'] as String?) ?? name;
    return rel == name ? name : rel;
  }

  /// [_files] in the order the user picked. Name order is pinyin-aware, so
  /// Chinese file names sort the way the app list does.
  List<Map<String, dynamic>> _ordered(SyncSort sort) {
    final list = List<Map<String, dynamic>>.of(_files);
    String byName(Map<String, dynamic> f) =>
        AppSearch.pinyinKey(_rowName(f));
    if (sort == SyncSort.modified) {
      list.sort((a, b) {
        final am = (a['modified'] as num?)?.toInt() ?? 0;
        final bm = (b['modified'] as num?)?.toInt() ?? 0;
        if (am != bm) return bm.compareTo(am);
        return byName(a).compareTo(byName(b));
      });
    } else {
      list.sort((a, b) => byName(a).compareTo(byName(b)));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final state = context.watch<AppState>();
    final byPkg = {
      for (final a in state.apps) a.packageName: a,
    };

    if (_loading && _files.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return _Message(
        icon: Icons.cloud_off,
        text: context.strings.t('加载失败\n{error}', {'error': _error}),
        actionLabel: context.strings.t('重试'),
        onAction: _load,
      );
    }
    if (_files.isEmpty) {
      return _Message(
        icon: Icons.folder_open,
        text: context.strings.t(
          '没有找到 APK\n{summary}',
          {'summary': widget.source.summary},
        ),
        actionLabel: context.strings.t('刷新'),
        onAction: _load,
      );
    }

    final files = _ordered(state.syncSort);
    return Column(
      children: [
        // A reload with rows already on screen keeps them visible; this bar
        // is the feedback that the explicit refresh is running.
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView.separated(
              itemCount: files.length + 1,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return _SourceHeader(
                    source: widget.source,
                    count: files.length,
                    cacheBytes: _cacheBytes,
                  );
                }
                return _buildItem(state, byPkg, files[i - 1]);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildItem(
    AppState state,
    Map<String, AppInfo> byPkg,
    Map<String, dynamic> f,
  ) {
    final name = f['name'] as String? ?? '';
    final rel = (f['rel'] as String?) ?? name;
    final remoteSize = (f['size'] as num?)?.toInt() ?? 0;
    final remoteModified = (f['modified'] as num?)?.toInt() ?? 0;
    final key = (f['path'] as String?) ?? name;
    final meta = RemoteClient.matchingCacheEntry(f, _cache[key]);
    final installing = _installing.contains(key);
    final progress = _progress[key];

    // Package identity: prefer parsed APK metadata, fall back to filename.
    final pkg = (meta?['packageName'] as String?)?.trim() ?? '';
    final installed = pkg.isNotEmpty
        ? byPkg[pkg]
        : _matchInstalled(state.apps, name);

    final apkName = (meta?['appName'] as String?)?.trim() ?? '';
    final apkVersion = (meta?['versionName'] as String?)?.trim() ?? '';
    final apkVersionCode = (meta?['versionCode'] as num?)?.toInt() ?? 0;
    final minSdk = (meta?['minSdk'] as num?)?.toInt() ?? 0;
    final size = (meta?['size'] as num?)?.toInt() ?? remoteSize;

    final (status, statusColor) =
        _status(state, meta, installed, apkVersionCode, pkg.isNotEmpty);

    final title = rel == name ? name : rel;
    final subtitleLines = <String>[
      if (apkName.isNotEmpty)
        context.strings.t('APK：{name}', {'name': apkName}),
      '${Fmt.size(size)}'
          '${remoteModified > 0 ? ' · ${Fmt.relative(remoteModified)}' : ''}',
      if (pkg.isNotEmpty) context.strings.t('包名：{pkg}', {'pkg': pkg}),
      if (apkVersion.isNotEmpty)
        context.strings.t('版本：{version}{code}', {
          'version': apkVersion,
          'code': apkVersionCode > 0 ? ' ($apkVersionCode)' : '',
        }),
      if (installed != null)
        context.strings.t('已安装：{name} v{version}', {
          'name': installed.appName,
          'version': installed.versionName,
        }),
      if (minSdk > 0) 'minSdk $minSdk',
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: _leading(f, meta, installed, apkName),
          title: Text(title),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              subtitleLines.join('\n'),
              style: const TextStyle(height: 1.4),
            ),
          ),
          isThreeLine: subtitleLines.length > 2,
          trailing: installing
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: installed == null
                          ? context.strings.t('安装')
                          : context.strings.t('更新'),
                      icon: const Icon(Icons.download_for_offline_outlined),
                      onPressed: () => _install(f),
                    ),
                    _itemMenu(f, cached: _cache.containsKey(key)),
                  ],
                ),
          onTap: installing ? null : () => _openDetail(f),
          onLongPress: installing ? null : () => _fetchInfo(f),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ),
              if (meta != null) ...[
                const SizedBox(width: 8),
                Text(
                  context.strings.t('已缓存'),
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (installing && progress != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 3,
            ),
          ),
      ],
    );
  }

  Widget _itemMenu(Map<String, dynamic> f, {required bool cached}) {
    final s = context.strings;
    return PopupMenuButton<String>(
      tooltip: s.t('更多'),
      icon: const Icon(Icons.more_vert),
      onSelected: (v) {
        switch (v) {
          case 'info':
            _fetchInfo(f);
          case 'refresh':
            _fetchInfo(f, force: true);
          case 'delete':
            _deleteCache(f);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'info',
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.info_outline),
            title: Text(s.t(cached ? '刷新 APK 信息' : '获取 APK 信息')),
          ),
        ),
        if (cached)
          PopupMenuItem(
            value: 'refresh',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.refresh),
              title: Text(s.t('忽略缓存重新获取')),
            ),
          ),
        if (cached)
          PopupMenuItem(
            value: 'delete',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.delete_outline),
              title: Text(s.t('删除该项缓存')),
            ),
          ),
      ],
    );
  }

  Widget _leading(
    Map<String, dynamic> f,
    Map<String, dynamic>? meta,
    AppInfo? installed,
    String apkName,
  ) {
    if (installed != null) {
      return AppIcon(packageName: installed.packageName, label: installed.appName);
    }
    final iconPath = meta?['iconPath'] as String?;
    if (iconPath != null && iconPath.isNotEmpty) {
      return FutureBuilder<Uint8List?>(
        future: _iconFor(iconPath),
        builder: (context, snap) => AppIcon(
          packageName: (meta?['packageName'] as String?) ?? '',
          label: apkName,
          bytes: snap.data,
        ),
      );
    }
    return const CircleAvatar(child: Icon(Icons.android));
  }

  /// Returns (label, color) describing the action for this APK.
  (String, Color) _status(
    AppState state,
    Map<String, dynamic>? meta,
    AppInfo? installed,
    int apkVersionCode,
    bool identityKnown,
  ) {
    final scheme = Theme.of(context).colorScheme;
    if (installed == null) {
      // Without parsed metadata we cannot tell whether it is a new app or a
      // package we simply could not match, so don't claim "新安装".
      if (!identityKnown) {
        return (context.strings.t('未获取信息（长按解析）'), scheme.onSurfaceVariant);
      }
      return (context.strings.t('新安装'), scheme.primary);
    }
    if (!identityKnown || apkVersionCode <= 0) {
      return (context.strings.t('更新（版本未知）'), Colors.orange);
    }
    final currentCode = installed.versionCode;
    if (apkVersionCode > currentCode) {
      return (
        context.strings.t('可更新 {from} → {to}', {
          'from': 'v${installed.versionName}',
          'to': apkVersionCode,
        }),
        Colors.green,
      );
    }
    if (apkVersionCode == currentCode) {
      return (
        context.strings.t('已是最新 ({version})', {
          'version': installed.versionName,
        }),
        scheme.onSurfaceVariant,
      );
    }
    return (
      context.strings.t('已安装更高版本 ({version})', {
        'version': installed.versionName,
      }),
      Colors.redAccent,
    );
  }

  static AppInfo? _matchInstalled(List<AppInfo> apps, String fileName) {
    final lower = fileName.toLowerCase();
    for (final a in apps) {
      final pkg = a.packageName.toLowerCase();
      if (pkg.isNotEmpty && lower.contains(pkg)) return a;
    }
    return null;
  }
}

class _SourceHeader extends StatelessWidget {
  const _SourceHeader({
    required this.source,
    required this.count,
    required this.cacheBytes,
  });
  final RemoteSource source;
  final int count;
  final int cacheBytes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.strings.t('发现 {n} 个 APK', {'n': count}) +
                (cacheBytes > 0
                    ? context.strings.t(' · 缓存 {size}', {
                        'size': Fmt.size(cacheBytes),
                      })
                    : ''),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            source.summary,
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.strings.t('点击查看详情；长按或 ⋮ 可获取信息、忽略缓存重新获取或删除单项缓存'),
            style: TextStyle(
              fontSize: 11,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.text,
    required this.actionLabel,
    required this.onAction,
  });
  final IconData icon;
  final String text;
  final String actionLabel;
  final Future<void> Function() onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(height: 1.5)),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}
