import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_strings.dart';
import '../models/apk_analysis.dart';
import '../utils/format.dart';
import '../utils/treemap.dart';

class ApkFileUsageScreen extends StatefulWidget {
  const ApkFileUsageScreen({super.key, required this.analysis});

  final ApkAnalysis analysis;

  @override
  State<ApkFileUsageScreen> createState() => _ApkFileUsageScreenState();
}

class _SizeItem {
  _SizeItem(this.name, {this.directory, this.file, this.overhead = false});

  final String name;
  final String? directory;
  final ApkFileEntry? file;
  final bool overhead;
  int packed = 0;
  int unpacked = 0;
  int count = 0;

  int bytes(bool expanded) => expanded ? unpacked : packed;

  void add(ApkFileEntry entry) {
    packed += entry.packedBytes;
    unpacked += entry.unpackedBytes;
    count++;
  }
}

class _ApkFileUsageScreenState extends State<ApkFileUsageScreen> {
  final _scroll = ScrollController();
  String _directory = '';
  bool _unpacked = false;
  bool _map = true;
  bool _flat = false;
  late List<_SizeItem> _items;
  late int _total;

  ApkAnalysis get _apk => widget.analysis;

  @override
  void initState() {
    super.initState();
    _regroup();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _regroup() {
    final folders = <String, _SizeItem>{};
    final items = <_SizeItem>[];
    var packed = 0;
    var unpacked = 0;
    for (final entry in _apk.archiveFiles ?? const <ApkFileEntry>[]) {
      if (!entry.path.startsWith(_directory)) continue;
      packed += entry.packedBytes;
      unpacked += entry.unpackedBytes;
      final slash = _flat ? -1 : entry.path.indexOf('/', _directory.length);
      if (slash >= 0) {
        final path = entry.path.substring(0, slash + 1);
        folders
            .putIfAbsent(
              path,
              () =>
                  _SizeItem(path.substring(_directory.length), directory: path),
            )
            .add(entry);
      } else {
        items.add(
          _SizeItem(entry.path.substring(_directory.length), file: entry)
            ..add(entry),
        );
      }
    }
    items.addAll(folders.values);
    if (_directory.isEmpty) {
      if (_apk.filesOmitted > 0) {
        items.add(
          _SizeItem('未列出的文件')
            ..count = _apk.filesOmitted
            ..packed = _apk.apkCompressedBytes - packed
            ..unpacked = _apk.apkUncompressedBytes - unpacked,
        );
      }
      final overhead = _apk.size - _apk.apkCompressedBytes;
      if (!_unpacked && overhead > 0) {
        items.add(_SizeItem('ZIP / 签名开销', overhead: true)..packed = overhead);
      }
    }
    items.sort((a, b) {
      final order = b.bytes(_unpacked).compareTo(a.bytes(_unpacked));
      return order == 0 ? a.name.compareTo(b.name) : order;
    });
    _items = items;
    _total = items.fold(0, (total, item) => total + item.bytes(_unpacked));
  }

  void _update(VoidCallback change) {
    setState(() {
      change();
      _regroup();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  String _share(int bytes) =>
      _total == 0 ? '—' : '${(100 * bytes / _total).toStringAsFixed(1)}%';

  String _name(AppStrings s, _SizeItem item) =>
      item.file != null || item.directory != null ? item.name : s.t(item.name);

  void _open(_SizeItem item) {
    final directory = item.directory;
    if (directory != null) {
      _update(() => _directory = directory);
      return;
    }
    final s = context.strings;
    final file = item.file;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(
                file?.path ?? s.t(item.name),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              if (item.overhead)
                Text(
                  '${Fmt.storage(item.packed)} · ${s.t('包括 ZIP 头、目录、对齐填充和 APK 签名块等。')}',
                )
              else ...[
                if (file == null)
                  Text(s.t('条目过多，以下大小包含未逐项列出的 {n} 个文件。', {'n': item.count})),
                Text(
                  s.t('包内 {packed} · 解压后 {unpacked}', {
                    'packed': Fmt.storage(item.packed),
                    'unpacked': Fmt.storage(item.unpacked),
                  }),
                ),
              ],
              if (file != null) ...[
                if (file.unpackedBytes > 0)
                  Text(
                    s.t('包内占原大小 {percent}', {
                      'percent':
                          '${(100 * file.packedBytes / file.unpackedBytes).toStringAsFixed(1)}%',
                    }),
                  ),
                Text(
                  s.t('ZIP 方法：{method}', {
                    'method': switch (file.method) {
                      0 => s.t('未压缩'),
                      8 => 'Deflate',
                      _ => '${file.method}',
                    },
                  }),
                ),
                TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: file.path));
                    Navigator.pop(context);
                  },
                  icon: const Icon(Icons.copy, size: 16),
                  label: Text(s.t('复制文件路径')),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(_SizeItem item, {VoidCallback? onTap}) {
    final s = context.strings;
    return ListTile(
      leading: Icon(
        item.directory != null
            ? Icons.folder_outlined
            : Icons.insert_drive_file_outlined,
      ),
      title: Text(_name(s, item), maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: item.directory == null
          ? null
          : Text(s.t('{n} 个文件', {'n': item.count})),
      trailing: Text(
        '${Fmt.storage(item.bytes(_unpacked))}\n${_share(item.bytes(_unpacked))}',
        textAlign: TextAlign.end,
      ),
      onTap: onTap ?? () => _open(item),
    );
  }

  Future<void> _openRemaining(int start) async {
    final item = await showModalBottomSheet<_SizeItem>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        builder: (_, controller) => ListView.builder(
          controller: controller,
          padding: const EdgeInsets.only(bottom: 16),
          itemCount: _items.length - start,
          itemBuilder: (_, i) => _row(
            _items[start + i],
            onTap: () => Navigator.pop(context, _items[start + i]),
          ),
        ),
      ),
    );
    if (mounted && item != null) _open(item);
  }

  Widget _treemap() {
    final s = context.strings;
    final scheme = Theme.of(context).colorScheme;
    final colors = [
      (scheme.primaryContainer, scheme.onPrimaryContainer),
      (scheme.secondaryContainer, scheme.onSecondaryContainer),
      (scheme.tertiaryContainer, scheme.onTertiaryContainer),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final bounds = Offset.zero & constraints.biggest;
        final shown = _items
            .take(48)
            .takeWhile(
              (item) =>
                  item.bytes(_unpacked) /
                      _total *
                      bounds.width *
                      bounds.height >=
                  700,
            )
            .toList();
        final restSize =
            _total -
            shown.fold<int>(0, (total, node) => total + node.bytes(_unpacked));
        final rectangles = layoutTreemap([
          for (final item in shown) item.bytes(_unpacked),
          if (restSize > 0) restSize,
        ], bounds);
        return Stack(
          children: [
            for (var i = 0; i < rectangles.length; i++)
              if (!rectangles[i].isEmpty)
                Positioned.fromRect(
                  rect: rectangles[i],
                  child: _tile(
                    rectangles[i],
                    i < shown.length
                        ? _name(s, shown[i])
                        : s.t('其余 {n} 项', {'n': _items.length - shown.length}),
                    i < shown.length ? shown[i].bytes(_unpacked) : restSize,
                    i < shown.length
                        ? colors[i % colors.length].$1
                        : scheme.surfaceContainerHighest,
                    i < shown.length
                        ? colors[i % colors.length].$2
                        : scheme.onSurface,
                    i < shown.length
                        ? () => _open(shown[i])
                        : () => _openRemaining(shown.length),
                  ),
                ),
          ],
        );
      },
    );
  }

  Widget _tile(
    Rect rect,
    String name,
    int bytes,
    Color background,
    Color color,
    VoidCallback onTap,
  ) {
    final size = Fmt.storage(bytes);
    return Semantics(
      button: true,
      label: '$name, $size',
      excludeSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.all(rect.shortestSide < 4 ? 0 : 1),
        child: Material(
          color: background,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(5),
          child: InkWell(
            onTap: onTap,
            child: rect.width >= 56 && rect.height >= 38
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                          width: rect.width - 10,
                          child: Text(
                            '$name\n$size',
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            softWrap: false,
                            style: TextStyle(color: color, fontSize: 12),
                          ),
                        ),
                      ),
                    ),
                  )
                : null,
          ),
        ),
      ),
    );
  }

  void _setMap(bool enabled) {
    setState(() => _map = enabled);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _up() {
    _update(() {
      final parent = _directory
          .substring(0, _directory.length - 1)
          .lastIndexOf('/');
      _directory = _directory.substring(0, parent + 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return PopScope(
      canPop: _directory.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _directory.isNotEmpty) _up();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.t('APK 文件占用')),
          actions: [
            IconButton(
              tooltip: s.t(_map ? '切换为列表' : '体积地图'),
              onPressed: () => _setMap(!_map),
              icon: Icon(
                _map ? Icons.view_list_outlined : Icons.dashboard_outlined,
              ),
            ),
          ],
        ),
        body: CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _apk.fileName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text(s.t('APK 包内')),
                          selected: !_unpacked,
                          onSelected: (_) => _update(() => _unpacked = false),
                        ),
                        ChoiceChip(
                          label: Text(s.t('解压后')),
                          selected: _unpacked,
                          onSelected: (_) => _update(() => _unpacked = true),
                        ),
                        FilterChip(
                          label: Text(s.t('最大文件')),
                          selected: _flat,
                          onSelected: (flat) => _update(() => _flat = flat),
                        ),
                      ],
                    ),
                    if (_directory.isNotEmpty)
                      TextButton.icon(
                        onPressed: _up,
                        icon: const Icon(Icons.arrow_upward),
                        label: Text(s.t('上一级')),
                      ),
                    Text(
                      '${_directory.isEmpty ? '/' : _directory} · ${Fmt.storage(_total)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      s.t(
                        _unpacked
                            ? '按 ZIP 声明的解压大小统计，不代表安装后占用。'
                            : '按 ZIP 条目压缩后的大小统计，签名和容器开销单列。',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_map && _total > 0)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: SizedBox(height: 300, child: _treemap()),
                ),
              ),
            if (_items.isEmpty)
              SliverToBoxAdapter(child: Center(child: Text(s.t('没有可显示的文件')))),
            SliverList.builder(
              itemCount: _items.length,
              itemBuilder: (_, i) => _row(_items[i]),
            ),
          ],
        ),
      ),
    );
  }
}
