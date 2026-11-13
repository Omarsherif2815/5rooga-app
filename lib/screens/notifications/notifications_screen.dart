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
/// first. Opened from the bell on Home; opening it marks them all as seen,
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
    // After the first frame: reads the newest updates and marks them seen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<NotificationsProvider>().markSeen();
    });
  }

  @override
  Widget build(BuildContext context) {
    final updates = context.watch<NotificationsProvider>().items;
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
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
                      'Updates about your outings will show up here.',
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
