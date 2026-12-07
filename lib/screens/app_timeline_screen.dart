import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/app_change.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/permissions.dart';

class AppTimelineScreen extends StatelessWidget {
  const AppTimelineScreen({super.key, required this.packageName});

  final String packageName;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = context.strings;
    final changes = state.meta[packageName]?.changes ?? const <AppChange>[];
    return Scaffold(
      appBar: AppBar(title: Text(s.t('变更时间线'))),
      body: ListView.builder(
        itemCount: changes.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return ListTile(
              title: Text(state.displayNameFor(packageName)),
              subtitle: Text(
                s.t(
                  changes.isEmpty
                      ? '还没有观察到变更。只记录囤囤扫描发现的变化。'
                      : '时间为囤囤扫描发现变更的时间。',
                ),
              ),
            );
          }
          final change = changes[i - 1];
          final (label, icon) = switch (change.kind) {
            AppChangeKind.installed => ('检测到安装', Icons.add_circle_outline),
            AppChangeKind.updated => ('检测到更新', Icons.update),
            AppChangeKind.removed => ('检测到卸载', Icons.remove_circle_outline),
            AppChangeKind.permissions => ('权限或签名变化', Icons.shield_outlined),
          };
          final versions = [
            change.before,
            change.after,
          ].where((v) => v.isNotEmpty).join(' → ');
          return ListTile(
            leading: Icon(icon),
            title: Text(s.t(label)),
            subtitle: Text(
              [
                Fmt.dateTime(change.at),
                if (versions.isNotEmpty) versions,
                if (change.added.isNotEmpty)
                  '${s.t('新增权限')}：${change.added.map(permissionLabel).join('、')}',
                if (change.removed.isNotEmpty)
                  '${s.t('移除权限')}：${change.removed.map(permissionLabel).join('、')}',
                if (change.signerChanged) s.t('签名变化'),
              ].join('\n'),
            ),
          );
        },
      ),
    );
  }
}
