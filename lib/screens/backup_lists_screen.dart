import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/app_info.dart';
import '../models/backup_list.dart';
import '../services/native_apps.dart';
import '../services/remote_client.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/install_helper.dart';
import '../utils/search.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_tile.dart';
import '../widgets/uninstall_reason.dart';

/// Body of the "备份" tab, embedded inside the snapshots screen.
class BackupListsTab extends StatelessWidget {
  const BackupListsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final lists = [...state.backupLists]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

    if (lists.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            context.strings.t(
              '还没有备份列表。\n把重要 / 想长期跟踪的应用放进列表，\n随时知道它们是否还在设备上。',
            ),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: lists.length,
      itemBuilder: (context, i) {
        final b = lists[i];
        final s = context.strings;
        final installed = b.packageNames
            .where((p) => state.appByPackage(p) != null)
            .length;
        final missing = b.packageNames.length - installed;
        return ListTile(
          leading: const CircleAvatar(child: Icon(Icons.inventory_2)),
          title: Text(
            b.name,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            '${s.t('{n} 个应用 · 已安装 {installed}', {
                  'n': b.packageNames.length,
                  'installed': installed,
                })}'
            '${missing > 0 ? s.t(' · 缺失 {n}', {'n': missing}) : ''}\n'
            '${s.t('更新于 {ago}', {'ago': Fmt.dateTime(b.updatedAt)})}'
            '${b.description.isNotEmpty ? ' · ${b.description}' : ''}',
          ),
          isThreeLine: true,
          trailing: PopupMenuButton<String>(
            onSelected: (v) => _onBackupListAction(context, state, b, v),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'open', child: Text(s.t('打开'))),
              PopupMenuItem(
                value: 'backup',
                child: Text(s.t('备份当前全部应用')),
              ),
              PopupMenuItem(value: 'rename', child: Text(s.t('重命名'))),
              PopupMenuItem(value: 'delete', child: Text(s.t('删除'))),
            ],
          ),
          onTap: () => openBackupListDetail(context, b),
        );
      },
    );
  }
}

Future<void> createBackupList(BuildContext context, AppState state) async {
  final nameController = TextEditingController();
  final descController = TextEditingController();
  final s = context.strings;
  final created = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(s.t('新建备份列表')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameController,
            autofocus: true,
            decoration: InputDecoration(
              labelText: s.t('名称'),
              hintText: s.t('例如：常用工具、必装应用'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: descController,
            decoration: InputDecoration(labelText: s.t('描述（可选）')),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(s.t('取消')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(s.t('创建')),
        ),
      ],
    ),
  );
  if (created != true) return;
  final b = await state.addBackupList(
    nameController.text.trim(),
    description: descController.text.trim(),
  );
  if (!context.mounted) return;
  openBackupListDetail(context, b);
}

Future<void> _onBackupListAction(
  BuildContext context,
  AppState state,
  BackupList b,
  String action,
) async {
  final s = context.strings;
  switch (action) {
    case 'open':
      openBackupListDetail(context, b);
      break;
    case 'backup':
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(s.t('备份当前全部应用')),
          content: Text(
            s.t('将把当前扫描到的 {n} 个应用全部加入「{list}」，', {
                  'n': state.apps.length,
                  'list': b.name,
                }) +
                s.t('并替换原有内容。'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.t('取消')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.t('确定')),
            ),
          ],
        ),
      );
      if (ok == true) await state.backupCurrentApps(b.id);
      break;
    case 'rename':
      final controller = TextEditingController(text: b.name);
      final name = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(s.t('重命名')),
          content: TextField(controller: controller, autofocus: true),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.t('取消')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: Text(s.t('保存')),
            ),
          ],
        ),
      );
      if (name != null && name.isNotEmpty) {
        await state.updateBackupList(b, name: name);
      }
      break;
    case 'delete':
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(s.t('删除备份列表')),
          content: Text(s.t('确定删除「{name}」吗？', {'name': b.name})),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.t('取消')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.t('删除')),
            ),
          ],
        ),
      );
      if (ok == true) await state.deleteBackupList(b.id);
      break;
  }
}

void openBackupListDetail(BuildContext context, BackupList b) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => BackupListDetailScreen(listId: b.id)),
  );
}

class BackupListDetailScreen extends StatelessWidget {
  const BackupListDetailScreen({super.key, required this.listId});

  final String listId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final list = state.backupLists.firstWhere((b) => b.id == listId);
    final members = list.packageNames
        .map((p) => state.appByPackage(p))
        .whereType<AppInfo>()
        .toList();

    final missing = list.packageNames
        .where((p) => state.appByPackage(p) == null)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(list.name),
        actions: [
          IconButton(
            tooltip: context.strings.t('添加应用'),
            icon: const Icon(Icons.add),
            onPressed: () => _showAddSheet(context, state, list),
          ),
        ],
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              context.strings.t(
                '共 {total} 个 · 已安装 {installed} · 缺失 {missing}',
                {
                  'total': list.packageNames.length,
                  'installed': members.length,
                  'missing': missing.length,
                },
              ),
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            ),
          ),
          if (list.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                list.description,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
              ),
            ),
          const Divider(),
          ...members.map(
            (app) => AppListTile(
              app: app,
              state: state,
              trailing: IconButton(
                icon: const Icon(Icons.remove_circle_outline),
                tooltip: context.strings.t('移出列表'),
                onPressed: () =>
                    state.toggleBackupMember(list.id, app.packageName),
              ),
            ),
          ),
          if (missing.isNotEmpty) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                context.strings.t('未安装 / 已卸载 ({n})', {
                  'n': missing.length,
                }),
                style: TextStyle(
                  color: Colors.grey.shade700,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ...missing.map((p) {
              final meta = state.metaFor(p);
              final s = context.strings;
              return ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0x22FF0000),
                  child: Icon(Icons.help_outline, color: Colors.redAccent),
                ),
                title: Text(
                  meta.lastKnownName.isEmpty ? p : meta.lastKnownName,
                  style: const TextStyle(fontSize: 14),
                ),
                subtitle: Text(
                  meta.uninstallReason.isNotEmpty
                      ? '🗑️ ${meta.uninstallReason}\n$p'
                      : (meta.reason.isNotEmpty
                            ? s.t('安装原因：{reason}\n{pkg}', {
                                'reason': meta.reason,
                                'pkg': p,
                              })
                            : s.t(
                                '{pkg}\n点击查找可用的安装包',
                                {'pkg': p},
                              )),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                isThreeLine: true,
                 onTap: () => _findInstaller(context, state, p),
                 onLongPress: () => showUninstallReasonDialog(
                  context,
                  state,
                  p,
                  meta.lastKnownName.isEmpty ? p : meta.lastKnownName,
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => state.toggleBackupMember(list.id, p),
                ),
              );
            }),
          ],
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Future<void> _findInstaller(BuildContext context, AppState state, String pkg) async {
    final s = context.strings;
    await state.ensureSnapshotsLoaded();
    if (!context.mounted) return;
    final expectedSigners = {
      for (final snapshot in state.snapshots)
        for (final entry in snapshot.entries)
          if (entry.packageName == pkg && entry.signature.isNotEmpty)
            entry.signature.toLowerCase().replaceAll(':', ''),
    };
    late final cached = RemoteClient.cacheIndexAll().then((entries) => entries
        .where((e) => e['packageName'] == pkg && (e['localPath'] as String? ?? '').isNotEmpty)
        .toList()..sort((a, b) => ((b['versionCode'] as num?)?.toInt() ?? 0)
            .compareTo((a['versionCode'] as num?)?.toInt() ?? 0)));
    final path = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('重新安装应用')),
        content: SizedBox(
          width: 420,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: cached,
            builder: (ctx, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator();
              }
              if (snap.hasError) return Text(s.t('无法读取 APK 缓存'));
              final entries = snap.data ?? const [];
              if (entries.isEmpty) return Text(s.t('没有找到这个应用的缓存安装包'));
              return ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: entries.length,
                  itemBuilder: (ctx, i) {
                    final item = entries[i];
                    return ListTile(
                      title: Text('${item['versionName'] ?? ''} (${item['versionCode'] ?? 0})'),
                      subtitle: Text('${item['name'] ?? pkg} · ${Fmt.size((item['size'] as num?)?.toInt() ?? 0)}'),
                      onTap: () => Navigator.pop(ctx, item['localPath']),
                    );
                  },
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: pkg)),
            child: Text(s.t('复制包名')),
          ),
          TextButton(
            onPressed: () async {
              final url = 'https://play.google.com/store/apps/details?id=${Uri.encodeQueryComponent(pkg)}';
              if (!await NativeApps.openUrl(url) && context.mounted) {
                _restoreMessage(context, s.t('无法打开应用商店'));
              }
            },
            child: Text(s.t('在 Google Play 查找')),
          ),
        ],
      ),
    );
    if (path == null || !context.mounted) return;

    // Confirm the actual file's identity; the cache index alone can be stale.
    late final analysis = NativeApps.analyzeApk(path);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => FutureBuilder(
        future: analysis,
        builder: (ctx, snap) {
          final apk = snap.data;
          if (apk == null) {
            return AlertDialog(
              content: snap.hasError
                  ? Text(s.t('无法读取所选安装包'))
                  : const LinearProgressIndicator(),
            );
          }
          final samePackage = apk.packageName == pkg;
          final signers = apk.signers.map((a) => a.sha256.toLowerCase().replaceAll(':', '')).toSet();
          final matches = signers.any(expectedSigners.contains);
          return AlertDialog(
            title: Text(apk.appName.isEmpty ? pkg : apk.appName),
            content: Text([
              '${apk.packageName}\n${apk.versionName} (${apk.versionCode})',
              if (!samePackage) s.t('安装包的包名与清单不一致')
              else if (expectedSigners.isEmpty) s.t('没有历史签名可比对，请确认安装包来源')
              else if (matches) s.t('有签名证书与历史快照一致')
              else s.t('未找到与历史快照一致的签名证书'),
            ].join('\n\n')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.t('取消'))),
              FilledButton(
                onPressed: samePackage ? () => Navigator.pop(ctx, true) : null,
                child: Text(s.t('安装')),
              ),
            ],
          );
        },
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final result = await installLocalApk(path);
      if (!context.mounted) return;
      _restoreMessage(context, s.t(switch (result) {
        InstallOutcome.handedOff => '已交给系统安装器',
        InstallOutcome.permissionNeeded => '请先允许「安装未知应用」，然后重试',
        InstallOutcome.failed => '无法调起系统安装器',
      }));
    } catch (_) {
      if (context.mounted) _restoreMessage(context, s.t('无法调起系统安装器'));
    }
  }

  void _restoreMessage(BuildContext context, String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  void _showAddSheet(BuildContext context, AppState state, BackupList list) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        var query = '';
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            final apps = AppSearch.rank(
              state.apps
                  .where((a) => !list.packageNames.contains(a.packageName))
                  .toList(),
              query,
              limit: 100,
            );
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.75,
              builder: (ctx, scrollController) => Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: TextField(
                      autofocus: true,
                      onChanged: (v) => setLocal(() => query = v),
                      decoration: InputDecoration(
                        hintText: context.strings.t('搜索要加入的应用'),
                        prefixIcon: const Icon(Icons.search),
                        filled: true,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      itemCount: apps.length,
                      itemBuilder: (context, i) {
                        final app = apps[i];
                        final name = state.displayNameFor(app.packageName);
                        return ListTile(
                          leading: AppIcon(
                            packageName: app.packageName,
                            label: name,
                          ),
                          title: Text(name),
                          subtitle: Text(
                            app.packageName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.add_circle_outline),
                          onTap: () {
                            state.toggleBackupMember(list.id, app.packageName);
                            setLocal(() {});
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
