import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/apk_analysis.dart';
import '../utils/format.dart';

class ApkLibrariesScreen extends StatefulWidget {
  const ApkLibrariesScreen({super.key, required this.analysis});

  final ApkAnalysis analysis;

  @override
  State<ApkLibrariesScreen> createState() => _ApkLibrariesScreenState();
}

class _ApkLibrariesScreenState extends State<ApkLibrariesScreen> {
  bool _managed = true;
  String? _abi;
  String _query = '';
  late final List<ApkLibrary> _all = widget.analysis.libraries.toList()
    ..sort((a, b) {
      final order = b.packedBytes.compareTo(a.packedBytes);
      return order == 0 ? a.path.compareTo(b.path) : order;
    });

  String _description(AppStrings s, ApkLibrary library) {
    final kind = switch (library.kind) {
      'store' => s.t('.NET 程序集容器'),
      'index' => s.t('旧版程序集清单'),
      'wrapped' => s.t('封装的 DLL'),
      'aot' => s.t('.NET 原生 AOT 库'),
      'embedded' => s.t('其他目录中的 .so'),
      'dll' => 'DLL',
      _ => s.t('Android 原生库'),
    };
    final format = switch (library.format) {
      'xalz' => 'XALZ (LZ4)',
      'xazs' => 'XAZS (Zstandard)',
      'xaba' => 'XABA',
      'elf' => 'ELF',
      'elf_xalz' => 'ELF / XALZ',
      'elf_xazs' => 'ELF / XAZS',
      'elf_managed' => 'ELF / .NET PE',
      'elf_pe' => 'ELF / PE',
      'managed' => '.NET PE',
      'pe' => 'PE',
      _ => '',
    };
    return [
      kind,
      if (library.abi.isNotEmpty) library.abi,
      if (format.isNotEmpty) format,
    ].join(' · ');
  }

  void _open(ApkLibrary library) {
    final s = context.strings;
    final matching = library.assemblies.where(
      (item) => item.name.toLowerCase().contains(_query),
    );
    final assemblies =
        (_query.isEmpty || library.path.toLowerCase().contains(_query)
                ? library.assemblies
                : matching)
            .toList()
          ..sort((a, b) {
            final order = b.bytes.compareTo(a.bytes);
            return order == 0 ? a.name.compareTo(b.name) : order;
          });
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(s.t('库文件详情'))),
          body: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(
                        library.path,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(_description(s, library)),
                      Text(
                        s.t('包内 {packed} · 解压后 {unpacked}', {
                          'packed': Fmt.storage(library.packedBytes),
                          'unpacked': Fmt.storage(library.unpackedBytes),
                        }),
                      ),
                      if (assemblies.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          s.t('程序集 {n} 项', {'n': library.assemblies.length}),
                        ),
                        Text(
                          s.t(
                            library.kind == 'index'
                                ? '旧版清单仅提供程序集名称。'
                                : '大小为容器内程序集映像的字节数，APK 中的压缩大小不能分摊到单个程序集。',
                          ),
                        ),
                      ] else if (library.kind == 'store' ||
                          library.kind == 'index') ...[
                        const SizedBox(height: 12),
                        Text(s.t('未能读取程序集索引，仍可查看容器大小。')),
                      ] else if (library.format.isEmpty) ...[
                        const SizedBox(height: 12),
                        Text(s.t('未确认二进制格式，类型按包内路径归类。')),
                      ],
                    ],
                  ),
                ),
              ),
              SliverList.builder(
                itemCount: assemblies.length,
                itemBuilder: (_, i) {
                  final entry = assemblies[i];
                  return ListTile(
                    title: SelectableText(entry.name),
                    trailing: entry.bytes < 0
                        ? null
                        : Text(Fmt.storage(entry.bytes)),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final types = _all.where(
      (library) => library.isManagedContainer == _managed,
    );
    final abis = types.map((library) => library.abi).toSet().toList()..sort();
    final entries = types
        .where(
          (library) =>
              (_abi == null || _abi == library.abi) &&
              (_query.isEmpty ||
                  library.path.toLowerCase().contains(_query) ||
                  library.assemblies.any(
                    (item) => item.name.toLowerCase().contains(_query),
                  )),
        )
        .toList();
    final packed = entries.fold<int>(
      0,
      (total, entry) => total + entry.packedBytes,
    );
    return Scaffold(
      appBar: AppBar(title: Text(s.t('DLL 与原生库'))),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: s.t('搜索库文件或程序集'),
                    ),
                    onChanged: (value) =>
                        setState(() => _query = value.trim().toLowerCase()),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('DLL / .NET'),
                        selected: _managed,
                        onSelected: (_) => setState(() {
                          _managed = true;
                          _abi = null;
                        }),
                      ),
                      ChoiceChip(
                        label: Text(s.t('原生库 / AOT')),
                        selected: !_managed,
                        onSelected: (_) => setState(() {
                          _managed = false;
                          _abi = null;
                        }),
                      ),
                      if (abis.length > 1)
                        PopupMenuButton<String>(
                          tooltip: s.t('筛选 ABI'),
                          initialValue: _abi ?? '*',
                          onSelected: (value) => setState(
                            () => _abi = value == '*' ? null : value,
                          ),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: '*',
                              child: Text(s.t('所有 ABI')),
                            ),
                            for (final abi in abis)
                              PopupMenuItem(
                                value: abi,
                                child: Text(
                                  abi.isEmpty ? s.t('未按 ABI 打包') : abi,
                                ),
                              ),
                          ],
                          child: Chip(
                            label: Text(switch (_abi) {
                              null => s.t('所有 ABI'),
                              '' => s.t('未按 ABI 打包'),
                              final abi => abi,
                            }),
                            avatar: const Icon(Icons.arrow_drop_down, size: 18),
                          ),
                        ),
                    ],
                  ),
                  Text(
                    s.t('{n} 项 · 包内 {size}', {
                      'n': entries.length,
                      'size': Fmt.storage(packed),
                    }),
                  ),
                  if (widget.analysis.librariesOmitted > 0)
                    Text(
                      s.t('另有 {n} 个库文件未逐项列出。', {
                        'n': widget.analysis.librariesOmitted,
                      }),
                    ),
                  if (entries.isEmpty) Text(s.t('没有符合条件的库文件')),
                ],
              ),
            ),
          ),
          SliverList.builder(
            itemCount: entries.length,
            itemBuilder: (_, i) {
              final library = entries[i];
              return ListTile(
                title: Text(
                  library.path,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(_description(s, library)),
                trailing: Text(Fmt.storage(library.packedBytes)),
                onTap: () => _open(library),
              );
            },
          ),
        ],
      ),
    );
  }
}
