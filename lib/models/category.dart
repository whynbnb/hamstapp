import '../l10n/app_strings.dart';

/// Reserved id for the automatic category that collects the author's own apps.
const String kAuthorCategoryId = '__author__';

/// Package prefix that identifies the author's own apps.
const String kAuthorPackagePrefix = 'me.whynbnb.';

/// The automatic category only shows when there are more than this many
/// matching apps installed.
const int kAuthorCategoryMinApps = 3;

class AppCategory {
  final String id;
  String name;
  int colorValue;
  String emoji;

  AppCategory({
    required this.id,
    required this.name,
    this.colorValue = 0xFF6C8CFF,
    this.emoji = '📦',
  });

  factory AppCategory.fromMap(Map<String, dynamic> map) => AppCategory(
        id: map['id'] as String,
        name: map['name'] as String? ?? AppStrings.current.t('未命名'),
        colorValue: map['colorValue'] as int? ?? 0xFF6C8CFF,
        emoji: map['emoji'] as String? ?? '📦',
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'colorValue': colorValue,
        'emoji': emoji,
      };
}
