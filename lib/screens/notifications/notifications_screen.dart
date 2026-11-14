import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/notifications_provider.dart';
import '../../router.dart';
import '../../services/deep_links.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';

/// Notifications: every update the backend sent this user (booking
/// accepted, bill closed, cash confirmed, a friend request...), newest
/// first. Opened from the bell on Home (or, for a venue manager, the bell
/// on their tabs: booking requests, payments to confirm...). Unread updates
/// say "New"; "Mark all as read" in the app bar (#32) marks them all read,
/// which clears the bell's badge. The demo has none.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    // After the first frame: reads the newest updates.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<NotificationsProvider>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final notifications = context.watch<NotificationsProvider>();
    final updates = notifications.items;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed: notifications.unreadCount == 0
                ? null
                : notifications.markAllRead,
            child: const Text('Mark all as read'),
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
                        _UpdateTile(
                          update: updates[i],
                          unread: notifications.isUnread(updates[i]),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

/// One update: its title and text, whatever its kind, and "New" while it is
/// [unread]. Tapping it opens its page (the outing, the bill, a booking)
/// when it has one.
class _UpdateTile extends StatelessWidget {
  const _UpdateTile({required this.update, required this.unread});

  final AppNotification update;
  final bool unread;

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
      title: Row(
        children: [
          Expanded(
            child: Text(
              update.title,
              style: unread
                  ? const TextStyle(fontWeight: FontWeight.w600)
                  : null,
            ),
          ),
          if (unread) ...[
            const SizedBox(width: AppSpacing.sm),
            Text(
              'New',
              style: context.text.labelMedium?.copyWith(
                color: context.colors.primary,
              ),
            ),
          ],
        ],
      ),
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
