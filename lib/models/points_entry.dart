/// One change to a member's points, stored at `pointsHistory/{uid}/{id}`:
/// positive when earned, negative when redeemed.
class PointsEntry {
  const PointsEntry({
    required this.id,
    required this.points,
    required this.label,
    required this.at,
    this.outingId,
  });

  final String id;
  final int points;

  /// What it was for, e.g. "Friday dinner".
  final String label;
  final DateTime at;
  final String? outingId;

  bool get isEarned => points > 0;

  factory PointsEntry.fromJson(String id, Map<String, dynamic> json) =>
      PointsEntry(
        id: id,
        points: (json['points'] as num?)?.toInt() ?? 0,
        label: json['label'] as String? ?? '',
        at: DateTime.parse(json['at'] as String),
        outingId: json['outingId'] as String?,
      );

  Map<String, dynamic> toJson() => {
    'points': points,
    'label': label,
    'at': at.toIso8601String(),
    'outingId': ?outingId,
  };
}
