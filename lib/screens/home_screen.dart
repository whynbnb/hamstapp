import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/web_app.dart';
import '../services/icon_cache.dart';
import '../services/native_apps.dart';
import '../state/app_state.dart';
import '../utils/actions.dart';
import 'global_search_screen.dart';
import '../widgets/collapsed_nav.dart';
import '../widgets/uninstall_reason.dart';
import '../widgets/web_app_editor.dart';
import 'apk_analyzer_screen.dart';
import 'apps_screen.dart';
import 'quick_launch_screen.dart';
import 'settings_screen.dart';
import 'snapshots_screen.dart';
import 'sync_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  /// Index of the Settings tab within [destinations] below.
  static const int _settingsTab = 3;

  late int _index;
  final Set<int> _visited = {};
  late final AppState _app;
  bool _wasScanning = false;

  /// Last tab that was not Settings, so leaving Settings can return to it.
  int _lastContentIndex = 0;

  bool _uninstallSheetVisible = false;
  bool _navOpen = false;

  /// The startup scan is requested at most once per app run: a failed scan
  /// leaves the app list empty, and retriggering on every frame would spin
  /// forever.
  bool _autoScanRequested = false;

  /// Launcher long-press shortcuts tapped while the app is running.
  StreamSubscription<String>? _shortcutSub;
  StreamSubscription<void>? _shareSub;
  bool _handlingShares = false;
  bool _shareCheckRequested = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _app = context.read<AppState>();
    _index = _app.lastHomeIndex.clamp(0, 3);
    _visited.add(_index);
    _wasScanning = _app.scanning;
    _app.addListener(_onScanChanged);
    if (_index != _settingsTab) _lastContentIndex = _index;
    // Launcher long-press shortcuts: one that started this process, plus any
    // tapped while it is alive.
    _shortcutSub = NativeApps.shortcuts.listen(_handleShortcut);
    unawaited(_consumeStartupShortcut());
    NativeApps.startListening();
    _shareSub = NativeApps.sharedItems.listen((_) => unawaited(_handleShares()));
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_handleShares()));
  }

  @override
  void dispose() {
    _app.removeListener(_onScanChanged);
    _shortcutSub?.cancel();
    _shareSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _handleShares() async {
    _shareCheckRequested = true;
    if (!mounted || _handlingShares) return;
    _handlingShares = true;
    try {
      while (mounted && _shareCheckRequested) {
        _shareCheckRequested = false;
        final item = await NativeApps.consumeSharedItem();
        if (!mounted || item == null) continue;
        _shareCheckRequested = true;
        final apk = item['apk'];
        if (apk != null && apk.isNotEmpty) {
          await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => ApkAnalyzerScreen(initialPath: apk),
          ));
          continue;
        }
        final text = item['text'] ?? '';
        final url = RegExp(r'''https?://[^\s<>"']+''', caseSensitive: false)
            .firstMatch(text)?.group(0) ?? '';
        if (WebApp.isValidUrl(url)) {
          await showWebAppEditor(context, _app, initialUrl: url);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
            context.strings.t(item['error'] == 'apk' ? '无法读取分享的 APK' : '分享内容里没有网址'),
          )));
        }
      }
    } finally {
      _handlingShares = false;
    }
  }

  void _onScanChanged() {
    final scanning = _app.scanning;
    if (_wasScanning && !scanning) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showAppsStats(context, _app);
      });
    }
    _wasScanning = scanning;
  }

  Future<void> _consumeStartupShortcut() async {
    final id = await NativeApps.consumeShortcut();
    if (id == null || !mounted) return;
    _handleShortcut(id);
  }

  /// Brings the matching screen forward for a launcher shortcut: `scan`,
  /// `recent`, `tiles`, or `app:<package>` for one of the recent apps the
  /// dynamic shortcuts offer.
  void _handleShortcut(String id) {
    if (!mounted) return;
    final state = context.read<AppState>();
    if (id.startsWith('app:')) {
      final packageName = id.substring(4);
      if (packageName.isNotEmpty) unawaited(launchApp(context, packageName));
      return;
    }
    // A tab in the 4x1 page strip: open the tile board on that page.
    if (id.startsWith('page:')) {
      final pageId = id.substring(5);
      final index = state.tilePages.indexWhere((p) => p.id == pageId);
      if (index >= 0) state.setCurrentTilePage(index);
      state.requestLaunchTab(1);
      _select(state, 0);
      return;
    }
    switch (id) {
      case 'apps':
        _select(state, 1);
      case 'search':
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const GlobalSearchScreen()),
        );
      case 'scan':
        _select(state, 1);
        unawaited(state.scan());
      case 'recent':
        state.requestLaunchTab(0);
        _select(state, 0);
      case 'tiles':
        state.requestLaunchTab(1);
        _select(state, 0);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Icon decodes are written back in a delayed batch; do not lose the last
    // batch if the app is backgrounded right after a list was painted.
    if (state == AppLifecycleState.paused) {
      unawaited(IconCache.instance.flush());
      return;
    }
    // Notification events that arrive while the app is backgrounded can be
    // missed, so re-read the counts whenever we come back to the foreground.
    if (state == AppLifecycleState.resumed) {
      final app = context.read<AppState>();
      unawaited(_syncNotifications(app));
      // Widget taps recorded while the app was in the background join the
      // launch statistics now; the schedule is refreshed right after.
      unawaited(app.consumeHomeWidgetLaunches());
      unawaited(app.syncHomeWidget());
      unawaited(app.refreshInstalledApps());
      // A changed wallpaper should change the theme without a restart.
      unawaited(app.refreshWallpaperColor());
    }
  }

  Future<void> _syncNotifications(AppState app) async {
    final diag = await app.notificationDiagnostics();
    // The system drops the listener now and then (and the rebind is rate
    // limited), so only ask for a reconnect when it is actually missing.
    if (diag['connected'] == false && await app.hasNotificationAccess()) {
      await app.syncNotificationBadges();
    } else {
      await app.refreshNotificationCounts();
    }
  }

  /// Runs the long-press action configured for the collapsed nav button.
  void _onCollapsedNavLongPress(AppState state, CollapsedNavLongPress action) {
    setState(() => _navOpen = false);
    switch (action) {
      case CollapsedNavLongPress.none:
        break;
      case CollapsedNavLongPress.launch:
        _select(state, 0, forceHaptic: true);
      case CollapsedNavLongPress.launchRecent:
        state.requestLaunchTab(0);
        _select(state, 0, forceHaptic: true);
      case CollapsedNavLongPress.launchTiles:
        state.requestLaunchTab(1);
        _select(state, 0, forceHaptic: true);
      case CollapsedNavLongPress.apps:
        _select(state, 1, forceHaptic: true);
      case CollapsedNavLongPress.appsSync:
        _select(state, 1, forceHaptic: true);
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const SyncScreen()),
        );
      case CollapsedNavLongPress.settings:
        _select(state, _settingsTab, forceHaptic: true);
    }
  }

  void _select(AppState state, int i, {bool forceHaptic = false}) {
    if (state.tileEditMode) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(context.strings.t('请先点击右上角「完成」结束磁贴编辑'))),
        );
      return;
    }
    if (i != _settingsTab) _lastContentIndex = i;
    if (i != _index || forceHaptic) state.haptic(HapticTrigger.mainTabs);
    state.setLastHomeIndex(i);
    setState(() {
      _index = i;
      _visited.add(i);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = context.strings;

    final destinations = [
      _NavItem(Icons.rocket_launch_outlined, Icons.rocket_launch, s.t('启动')),
      _NavItem(Icons.apps_outlined, Icons.apps, s.t('应用')),
      _NavItem(Icons.compare_arrows_outlined, Icons.compare_arrows, s.t('快照')),
      _NavItem(Icons.settings_outlined, Icons.settings, s.t('设置')),
    ];

    // First launch: nothing scanned yet -> kick off a scan automatically. Only
    // requested once per run: a failed scan leaves the list empty, and retrying
    // on every frame would spin forever. Counted on installed apps, so a
    // cleared scan cache (or a list holding only web entries) still rescans.
    if (state.initialized &&
        state.installedApps.isEmpty &&
        !state.scanning &&
        !_autoScanRequested) {
      _autoScanRequested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && state.installedApps.isEmpty && !state.scanning) {
          state.scan();
        }
      });
    }

    // After a scan detects uninstalls (current vs last snapshot) ask for reasons.
    if (state.pendingUninstalls.isNotEmpty && !_uninstallSheetVisible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || state.pendingUninstalls.isEmpty) return;
        _uninstallSheetVisible = true;
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (_) => UninstallReasonSheet(state: state),
        ).whenComplete(() => _uninstallSheetVisible = false);
      });
    }

    const screens = [
      QuickLaunchScreen(),
      AppsScreen(showStatsAfterScan: false),
      SnapshotsScreen(),
      SettingsScreen(),
    ];

    final mq = MediaQuery.of(context);
    final mode = state.resolvedNavMode(mq.size.width, mq.size.height);
    final collapsed = mode == NavMode.collapsed;

    // The scope lets every top-level screen render the fixed top-left button
    // without knowing about the home layout. Tapping it opens the panel;
    // long-pressing it runs whichever action was picked in Settings (or
    // nothing, when that action is 无).
    final longPress = state.collapsedNavLongPress;
    final body = CollapsedNavScope(
      active: collapsed,
      onOpen: () => setState(() => _navOpen = !_navOpen),
      onLongPress: longPress == CollapsedNavLongPress.none
          ? null
          : () => _onCollapsedNavLongPress(state, longPress),
      child: IndexedStack(
        index: _index,
        children: [
          for (var i = 0; i < screens.length; i++)
            if (_visited.contains(i))
              TickerMode(enabled: i == _index, child: screens[i])
            else
              const SizedBox.shrink(),
        ],
      ),
    );

    final Widget scaffold = switch (mode) {
      NavMode.rail => Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: (i) => _select(state, i),
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final d in destinations)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon),
                    label: Text(d.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      ),
      NavMode.collapsed => Scaffold(
        body: Stack(
          children: [
            Positioned.fill(child: body),
            if (_navOpen)
              _CollapsedNavOverlay(
                index: _index,
                destinations: destinations,
                onDismiss: () => setState(() => _navOpen = false),
                onSelect: (i) {
                  setState(() => _navOpen = false);
                  _select(state, i);
                },
              ),
          ],
        ),
      ),
      NavMode.auto || NavMode.bottom => Scaffold(
        body: body,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => _select(state, i),
          destinations: [
            for (final d in destinations)
              NavigationDestination(
                icon: Icon(d.icon),
                selectedIcon: Icon(d.selectedIcon),
                label: d.label,
              ),
          ],
        ),
      ),
    };

    // System back on the Settings tab returns to the tab it was opened from
    // instead of leaving the app; every other tab keeps the default behaviour.
    return PopScope(
      canPop: _index != _settingsTab,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _index != _settingsTab) return;
        _select(state, _lastContentIndex);
      },
      child: scaffold,
    );
  }
}

/// A single top-level destination, shared by all navigation presentations.
class _NavItem {
  const _NavItem(this.icon, this.selectedIcon, this.label);

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// Panel revealed from the top-left button in collapsed mode. Anchored below
/// the AppBar so it never hides the header, and dismisses on any outside tap.
class _CollapsedNavOverlay extends StatelessWidget {
  const _CollapsedNavOverlay({
    required this.index,
    required this.destinations,
    required this.onSelect,
    required this.onDismiss,
  });

  final int index;
  final List<_NavItem> destinations;
  final ValueChanged<int> onSelect;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final top = MediaQuery.of(context).padding.top + kToolbarHeight + 8;

    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: onDismiss,
        child: Stack(
          children: [
            Positioned(
              left: 12,
              top: top,
              child: Material(
                color: scheme.surfaceContainerHigh,
                elevation: 8,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < destinations.length; i++)
                      _item(context, i, scheme),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _item(BuildContext context, int i, ColorScheme scheme) {
    final selected = i == index;
    final d = destinations[i];
    return InkWell(
      onTap: () => onSelect(i),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? d.selectedIcon : d.icon,
              size: 20,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Text(
              d.label,
              style: TextStyle(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? scheme.primary : scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
