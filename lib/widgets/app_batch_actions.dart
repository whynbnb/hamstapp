import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../state/app_state.dart';

/// Selection toolbar shared by search results and category collections.
class AppBatchActions extends StatelessWidget {
  const AppBatchActions({
    super.key,
    required this.state,
    required this.packages,
    required this.selectAll,
    required this.clear,
  });

  final AppState state;
  final Set<String> packages;
  final VoidCallback selectAll;
  final VoidCallback clear;

  Future<String?> _pick(
    BuildContext context,
    String title,
    List<(String, String)> items,
  ) => showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(title),
      children: [
        for (final (id, label) in items)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, id),
            child: Text(label),
          ),
      ],
    ),
  );

  Future<void> _apply(BuildContext context, String action) async {
    final s = context.strings;
    final messenger = ScaffoldMessenger.of(context);
    final selected = packages.toSet();
    String? categoryId;
    String? backupListId;
    if (action == 'category') {
      categoryId = await _pick(context, s.t('添加分类'), [
        for (final c in state.sortedCategories) (c.id, '${c.emoji} ${c.name}'),
      ]);
      if (categoryId == null || !context.mounted) return;
    }
    if (action == 'backup') {
      backupListId = await _pick(context, s.t('加入备份列表'), [
        for (final b in state.backupLists) (b.id, b.name),
      ]);
      if (backupListId == null || !context.mounted) return;
    }

    void showError() {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(s.t('保存失败'))));
      }
    }

    try {
      final result = await state.organizeApps(
        selected,
        categoryId: categoryId,
        backupListId: backupListId,
        favorite: switch (action) {
          'favorite' => true,
          'unfavorite' => false,
          _ => null,
        },
        hidden: switch (action) {
          'hide' => true,
          'unhide' => false,
          _ => null,
        },
      );
      if (context.mounted) clear();
      if (!messenger.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(s.t('已更改 {n} 个应用', {'n': result.count})),
            action: result.count == 0
                ? null
                : SnackBarAction(
                    label: s.t('撤销'),
                    onPressed: () async {
                      try {
                        await result.undo();
                      } catch (_) {
                        showError();
                      }
                    },
                  ),
          ),
        );
    } catch (_) {
      showError();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return ListTile(
      dense: true,
      leading: IconButton(
        tooltip: s.t('退出多选'),
        icon: const Icon(Icons.close),
        onPressed: clear,
      ),
      title: Text(s.t('已选择 {n} 个应用', {'n': packages.length})),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: s.t('全选当前结果'),
            icon: const Icon(Icons.select_all),
            onPressed: selectAll,
          ),
          PopupMenuButton<String>(
            tooltip: s.t('批量整理'),
            onSelected: (action) => _apply(context, action),
            itemBuilder: (_) => [
              for (final (action, label, enabled) in [
                ('category', '添加分类', state.categories.isNotEmpty),
                ('backup', '加入备份列表', state.backupLists.isNotEmpty),
                ('favorite', '添加收藏', true),
                ('unfavorite', '取消收藏', true),
                ('hide', '隐藏应用', true),
                ('unhide', '取消隐藏', true),
              ])
                PopupMenuItem(
                  value: action,
                  enabled: enabled,
                  child: Text(s.t(label)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
