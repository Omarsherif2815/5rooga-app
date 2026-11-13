import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/notifications_provider.dart';
import '../router.dart';

/// The bell in a venue manager's app bars: opens the Notifications screen,
/// with a badge for the unread updates (new booking requests, cash to
/// confirm, a bill closed...). Members have their own bell on Home.
class NotificationsBell extends StatelessWidget {
  const NotificationsBell({super.key});

  @override
  Widget build(BuildContext context) {
    final unread = context.watch<NotificationsProvider>().unreadCount;
    return IconButton(
      tooltip: unread == 0 ? 'Notifications' : 'Notifications, $unread unread',
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text('$unread'),
        child: const Icon(Icons.notifications_none),
      ),
      onPressed: () => Navigator.pushNamed(context, Routes.notifications),
    );
  }
}
