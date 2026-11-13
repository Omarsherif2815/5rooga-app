/// Someone in the group.
class Member {
  const Member({
    required this.id,
    required this.name,
    required this.colorIndex,
  });

  final String id;
  final String name;

  /// Position in the group, used to pick their person colour
  /// (colours repeat after 3).
  final int colorIndex;

  factory Member.fromJson(String id, Map<String, dynamic> json) => Member(
    id: id,
    name: json['name'] as String? ?? '',
    colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
  );

  Map<String, dynamic> toJson() => {'name': name, 'colorIndex': colorIndex};
}
