/// One update on the Notifications screen, written by the backend at
/// `notifications/{uid}/{id}` (e.g. "Café Nile accepted your booking").
class AppNotification {
  const AppNotification({
    required this.id,
    required this.event,
    required this.title,
    required this.body,
    required this.at,
    this.route,
    this.outingId,
  });

  final String id;

  /// What happened, e.g. "bookingAccepted" (§7.4's event names).
  final String event;
  final String title;
  final String body;
  final DateTime at;

  /// The page it opens, e.g. "/outing", with [outingId] as its argument.
  final String? route;
  final String? outingId;

  /// The same data a push message carries, for `routeFor` in deep_links.dart.
  Map<String, dynamic> get link => {'route': route, 'outingId': outingId};

  factory AppNotification.fromJson(
    String id,
    Map<String, dynamic> json,
  ) => AppNotification(
    id: id,
    event: json['event'] as String? ?? '',
    title: json['title'] as String? ?? '',
    body: json['body'] as String? ?? '',
    // A broken time sorts last instead of breaking the whole list.
    at: DateTime.tryParse(json['at'] as String? ?? '') ?? DateTime.utc(2000),
    route: json['route'] as String?,
    outingId: json['outingId'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'event': event,
    'title': title,
    'body': body,
    'at': at.toIso8601String(),
    'route': ?route,
    'outingId': ?outingId,
  };
}
