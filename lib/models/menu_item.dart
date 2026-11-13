import '../logic/money.dart';
import 'json.dart';

/// The sections of a menu, in the order they are shown.
enum MenuSection {
  starters('Starters'),
  mains('Mains'),
  desserts('Desserts'),
  drinks('Drinks');

  const MenuSection(this.label);
  final String label;
}

/// Small labels on a dish. Always shown as text, never colour alone.
enum DishTag {
  spicy('Spicy'),
  vegetarian('Vegetarian'),
  goodToShare('Good to share');

  const DishTag(this.label);
  final String label;
}

/// One thing on a venue's menu.
class MenuItem {
  const MenuItem({
    required this.id,
    required this.name,
    required this.price,
    this.section = MenuSection.mains,
    this.description = '',
    this.tags = const {},
    this.available = true,
    this.photoPath,
  });

  final String id;
  final String name;
  final Money price;
  final MenuSection section;
  final String description;
  final Set<DishTag> tags;

  /// False when the venue marks it sold out for today.
  final bool available;

  /// A photo the venue added: an `https://` URL once uploaded, or a file on
  /// this phone before that. Null means no photo (a placeholder is shown).
  final String? photoPath;

  /// Reads a dish stored at `menus/{venueId}/{id}`. Prices are piastres.
  factory MenuItem.fromJson(String id, Map<String, dynamic> json) {
    return MenuItem(
      id: id,
      name: json['name'] as String? ?? '',
      price: Money((json['price'] as num?)?.toInt() ?? 0),
      section: enumByName(
        MenuSection.values,
        json['section'],
        MenuSection.mains,
      ),
      description: json['description'] as String? ?? '',
      tags: {
        for (final tag in (json['tags'] as List?) ?? const [])
          if (tag != null) enumByName(DishTag.values, tag, DishTag.goodToShare),
      },
      available: json['available'] as bool? ?? true,
      photoPath: json['photoUrl'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'price': price.piastres,
    'section': section.name,
    if (description.isNotEmpty) 'description': description,
    if (tags.isNotEmpty) 'tags': [for (final t in tags) t.name],
    'available': available,
    // A local file path never leaves the phone (the rules reject it too).
    if (photoPath?.startsWith('https://') ?? false) 'photoUrl': photoPath,
  };

  MenuItem copyWith({
    String? name,
    Money? price,
    MenuSection? section,
    String? description,
    Set<DishTag>? tags,
    bool? available,
    String? photoPath,
    bool clearPhoto = false,
  }) {
    return MenuItem(
      id: id,
      name: name ?? this.name,
      price: price ?? this.price,
      section: section ?? this.section,
      description: description ?? this.description,
      tags: tags ?? this.tags,
      available: available ?? this.available,
      photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
    );
  }
}
