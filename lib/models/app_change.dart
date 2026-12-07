/// A change observed by a successful scan, stored with the app's metadata.
enum AppChangeKind { installed, updated, removed, permissions }

class AppChange {
  const AppChange({
    required this.kind,
    required this.at,
    this.before = '',
    this.after = '',
    this.stamp = 0,
    this.added = const [],
    this.removed = const [],
    this.signerChanged = false,
  });

  final AppChangeKind kind;
  final int at;
  final String before;
  final String after;
  final int stamp;
  final List<String> added;
  final List<String> removed;
  final bool signerChanged;

  static AppChange? fromMap(Object? data) {
    if (data is! Map || data['at'] is! int) return null;
    final kind = AppChangeKind.values
        .where((k) => k.name == data['kind'])
        .firstOrNull;
    if (kind == null) return null;
    return AppChange(
      kind: kind,
      at: data['at'] as int,
      before: data['before'] as String? ?? '',
      after: data['after'] as String? ?? '',
      stamp: data['stamp'] as int? ?? 0,
      added: (data['added'] as List?)?.whereType<String>().toList() ?? const [],
      removed:
          (data['removed'] as List?)?.whereType<String>().toList() ?? const [],
      signerChanged: data['signer'] == true,
    );
  }

  Map<String, dynamic> toMap() => {
    'kind': kind.name,
    'at': at,
    if (before.isNotEmpty) 'before': before,
    if (after.isNotEmpty) 'after': after,
    if (stamp != 0) 'stamp': stamp,
    if (added.isNotEmpty) 'added': added,
    if (removed.isNotEmpty) 'removed': removed,
    if (signerChanged) 'signer': true,
  };
}
