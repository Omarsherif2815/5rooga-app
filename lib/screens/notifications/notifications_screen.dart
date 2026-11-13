import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/notifications_provider.dart';
import '../../router.dart';
import '../../services/backend_api.dart';
import '../../services/deep_links.dart';
import '../../services/services.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';

/// Notifications: every update the backend sent this user (booking
/// accepted, bill closed, cash confirmed, a friend request...), newest
/// first. Opened from the bell on Home (or, for a venue manager, the bell
/// on their tabs: booking requests, payments to confirm...); opening it marks them all as seen,
/// which clears the bell's badge. The demo has none.
///
/// With the backend (live mode) the app bar has "Send me a test
/// notification" (#21): the backend pushes to this user's own phones and a
/// SnackBar tells how many got it.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  /// True while the test notification is on its way.
  bool _sending = false;

  bool _canTest(BuildContext context) {
    final services = context.read<Services>();
    return !services.isDemo && services.backend != null;
  }

  /// Asks the backend to push a test notification to this user's phones,
  /// then says in a SnackBar what happened.
  Future<void> _sendTest() async {
    final messenger = ScaffoldMessenger.of(context);
    final backend = context.read<Services>().backend!;
    setState(() => _sending = true);
    String text;
    try {
      final result = await backend.sendTestPush();
      text = testPushText(result.tried, result.succeeded);
    } on BackendException catch (e) {
      text = 'Server error: ${e.message}';
    } on Object {
      text = 'No connection to the server. Check your internet.';
    }
    if (!mounted) return;
    setState(() => _sending = false);
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  void initState() {
    super.initState();
    // After the first frame: reads the newest updates and marks them seen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<NotificationsProvider>().markSeen();
    });
  }

  @override
  Widget build(BuildContext context) {
    final updates = context.watch<NotificationsProvider>().items;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (_canTest(context))
            IconButton(
              tooltip: 'Send me a test notification',
              icon: const Icon(Icons.send_to_mobile_outlined),
              onPressed: _sending ? null : _sendTest,
            ),
        ],
      ),
      body: updates.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.notifications_none,
                      size: 48,
                      color: context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text('No notifications', style: context.text.titleMedium),
                    Text(
                      'Updates about your outings and bookings will show up here.',
                      style: context.text.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                AppSpacing.sm,
                AppSpacing.screen,
                AppSpacing.xl,
              ),
              children: [
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < updates.length; i++) ...[
                        if (i > 0) const Divider(),
                        _UpdateTile(update: updates[i]),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

/// One update: its title and text, whatever its kind. Tapping it opens its
/// page (the outing, the bill, a booking) when it has one.
class _UpdateTile extends StatelessWidget {
  const _UpdateTile({required this.update});

  final AppNotification update;

  @override
  Widget build(BuildContext context) {
    final page = routeFor(update.link);
    final opensPage = page.name != Routes.notifications;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: context.colors.surfaceContainer,
        foregroundColor: context.colors.onSurfaceVariant,
        child: const Icon(Icons.notifications_none, size: 20),
      ),
      title: Text(update.title),
      subtitle: update.body.isEmpty ? null : Text(update.body),
      trailing: opensPage ? const Icon(Icons.chevron_right) : null,
      onTap: opensPage
          ? () => Navigator.pushNamed(
              context,
              page.name!,
              arguments: page.arguments,
            )
          : null,
    );
  }
}

/// The SnackBar text after a test notification: the backend [tried] this
/// many saved phones and [succeeded] on this many.
String testPushText(int tried, int succeeded) {
  if (tried == 0) {
    return "This phone isn't saved for push yet. Allow notifications for "
        '5rooga in Android settings, then close and open the app.';
  }
  if (succeeded == 0) {
    return "Firebase couldn't reach your phone. Close and open the app to "
        'save it again, then try once more.';
  }
  final phones = tried == 1 ? 'phone' : 'phones';
  return 'Test notification sent to $succeeded of $tried $phones.';
}
