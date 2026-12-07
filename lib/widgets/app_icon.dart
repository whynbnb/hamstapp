import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/custom_icons.dart';
import '../services/icon_cache.dart';
import '../services/native_apps.dart';
import '../services/notification_badges.dart';

/// Below this icon size a badge would be unreadable, so it is skipped (e.g. a
/// tiny 1x1 tile).
const double _kMinBadgeSize = 24;

/// Shows an app icon, preferring the app's persistent [IconCache] so a
/// previously seen icon paints immediately instead of flashing a loading
/// spinner. A cache miss is fetched from the native side once and remembered.
class AppIcon extends StatefulWidget {
  const AppIcon({
    super.key,
    required this.packageName,
    required this.label,
    this.size = 44,
    this.bytes,
    this.filePath,
    this.activity,
    this.showNotificationBadge = true,
  });

  final String packageName;
  final String label;
  final double size;

  /// Pre-decoded icon bytes (e.g. read from a downloaded APK). When set the
  /// icon is not fetched from the native side.
  final Uint8List? bytes;

  /// On-disk icon of a cached APK, loaded by Flutter's shared image cache.
  final String? filePath;

  /// Show the icon of this launcher entry instead of the app's own. Null uses
  /// whichever entry the app has pinned ([IconCache.activityFor]).
  final String? activity;

  /// When false no badge is drawn here. The launch screen's tiles use this and
  /// draw the bubble on the tile's own corner instead.
  final bool showNotificationBadge;

  @override
  State<AppIcon> createState() => _AppIconState();
}

class _AppIconState extends State<AppIcon> {
  Uint8List? _bytes;
  bool _loading = false;

  int _request = 0;

  @override
  void initState() {
    super.initState();
    // Repaint when the shared cache is replaced (e.g. the settings "refresh
    // icon cache" action or a data import).
    IconCache.instance.addListener(_onCacheChanged);
    CustomIcons.instance.addListener(_onCustomChanged);
    NotificationBadges.instance.addListener(_onBadgesChanged);
    _resolve();
  }

  @override
  void didUpdateWidget(covariant AppIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.packageName != widget.packageName ||
        oldWidget.activity != widget.activity ||
        oldWidget.bytes != widget.bytes ||
        oldWidget.filePath != widget.filePath) {
      _resolve();
    }
  }

  @override
  void dispose() {
    IconCache.instance.removeListener(_onCacheChanged);
    CustomIcons.instance.removeListener(_onCustomChanged);
    NotificationBadges.instance.removeListener(_onBadgesChanged);
    super.dispose();
  }

  void _onCacheChanged() {
    if (!mounted) return;
    setState(() {
      // The cache was replaced or the pinned entry changed: re-resolve, and
      // allow a fetch when the new slot has nothing yet.
      _resolve();
    });
  }

  void _onBadgesChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _onCustomChanged() {
    if (!mounted) return;
    setState(() {
      _resolve();
    });
  }

  /// Cache slot this widget paints: the app's own icon, or a pinned entry's.
  String get _slot =>
      IconCache.instance.slotFor(widget.packageName, widget.activity);

  /// Decide what to paint for the current package. Called outside build, so it
  /// assigns fields directly.
  void _resolve() {
    final request = ++_request;
    // A user-chosen icon wins over everything else: that is the whole point of
    // choosing one.
    final custom = CustomIcons.instance.bytesFor(widget.packageName);
    if (custom != null) {
      _bytes = custom;
      _loading = false;
      return;
    }
    if (widget.bytes != null) {
      _bytes = widget.bytes;
      _loading = false;
      return;
    }
    if (widget.filePath != null) {
      _bytes = null;
      _loading = false;
      return;
    }
    final cached = IconCache.instance[_slot];
    if (cached != null) {
      _bytes = cached;
      _loading = false;
      return;
    }
    // Not cached: fetch once and remember it.
    _bytes = null;
    _loading = true;
    _fetch(request);
  }

  Future<void> _fetch(int request) async {
    final slot = _slot;
    final activity = IconCache.slotActivity(slot);
    Uint8List? bytes;
    try {
      bytes = await NativeApps.getAppIcon(
        widget.packageName,
        size: IconCache.fetchSize,
        activity: activity,
        iconPack: IconCache.instance.iconPack,
      );
    } catch (_) {
      bytes = null;
    }
    if (!mounted || request != _request) return;
    if (bytes != null && bytes.isNotEmpty) {
      IconCache.instance.put(slot, bytes);
    }
    setState(() {
      _bytes = bytes;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final icon = _buildIcon(context);
    if (!widget.showNotificationBadge) return icon;
    final count = NotificationBadges.instance.countFor(widget.packageName);
    if (count <= 0 || widget.size < _kMinBadgeSize) return icon;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        icon,
        Positioned(
          top: 0,
          right: 0,
          child: IconNotificationBadge(
            count: count,
            iconSize: widget.size,
            mode: NotificationBadges.instance.modeFor(
              NotificationBadgeSurface.list,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIcon(BuildContext context) {
    final bytes = _bytes;
    final path = widget.filePath;
    final ImageProvider? source = bytes != null
        ? MemoryImage(bytes)
        : path != null
        ? FileImage(File(path))
        : null;
    if (source == null) return _placeholder();

    final radius = BorderRadius.circular(widget.size * 0.26);
    final pixels = (widget.size * MediaQuery.devicePixelRatioOf(context)).ceil();
    // Round up so nearby display sizes share one decoded image. Keep the
    // source's aspect ratio and never upscale a smaller original in memory.
    final decodeSize = ((pixels + 15) ~/ 16 * 16).clamp(16, IconCache.fetchSize);
    return ClipRRect(
      borderRadius: radius,
      child: Image(
        key: ValueKey((_slot, path)),
        image: ResizeImage(
          source,
          width: decodeSize,
          height: decodeSize,
          policy: ResizeImagePolicy.fit,
        ),
        width: widget.size,
        height: widget.size,
        gaplessPlayback: true,
        filterQuality: FilterQuality.low,
        errorBuilder: (_, _, _) => _placeholder(),
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      width: widget.size,
      height: widget.size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.size * 0.26),
        color: _colorFor(widget.label),
      ),
      child: _loading
          ? SizedBox(
              width: widget.size * 0.4,
              height: widget.size * 0.4,
              child: const CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(
              widget.label.isEmpty ? '?' : widget.label.characters.first,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: widget.size * 0.45,
              ),
            ),
    );
  }

  Color _colorFor(String label) {
    final hash = label.codeUnits.fold<int>(0, (p, c) => p * 31 + c);
    final hue = (hash % 360).abs().toDouble();
    return HSLColor.fromAHSL(1, hue, 0.55, 0.55).toColor();
  }
}

/// The little unread bubble drawn on top-right of an [AppIcon].
///
/// Renders as a plain dot or a count pill depending on [mode]; the geometry
/// scales with [iconSize] so a tile icon and a list icon both look right.
class IconNotificationBadge extends StatelessWidget {
  const IconNotificationBadge({
    super.key,
    required this.count,
    required this.iconSize,
    required this.mode,
  });

  final int count;
  final double iconSize;
  final NotificationBadgeMode mode;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (mode == NotificationBadgeMode.dot) {
      final d = (iconSize * 0.26).clamp(6.0, 14.0).toDouble();
      return Container(
        width: d,
        height: d,
        decoration: BoxDecoration(color: scheme.error, shape: BoxShape.circle),
      );
    }
    final h = (iconSize * 0.36).clamp(12.0, 26.0).toDouble();
    return Container(
      constraints: BoxConstraints(minWidth: h),
      height: h,
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(horizontal: h * 0.28),
      decoration: BoxDecoration(
        color: scheme.error,
        borderRadius: BorderRadius.circular(h),
      ),
      child: Text(
        NotificationBadges.labelFor(count),
        style: TextStyle(
          color: scheme.onError,
          fontSize: h * 0.62,
          fontWeight: FontWeight.w700,
          height: 1.0,
        ),
      ),
    );
  }
}
