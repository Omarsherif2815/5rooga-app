import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/notifications_provider.dart';
import '../../providers/outings_provider.dart';
import '../../providers/todos.dart';
import '../../router.dart';
import '../../services/deep_links.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/state_message.dart';

/// Inbox: everything waiting for you, across all your outings ("Needs
/// you"), then what happened lately ("Updates", from the backend; none in
/// demo mode). The shell marks the updates as seen when the Inbox opens.
class InboxScreen extends StatelessWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final outings = context.watch<OutingsProvider>();
    final todos = outings.todos;
    final updates = context.watch<NotificationsProvider>().items;
    final listError = outings.listError;

    return Scaffold(
      appBar: AppBar(title: const Text('Inbox')),
      body: todos.isEmpty && updates.isEmpty && outings.listLoading
          ? const LoadingMessage('Loading your inbox')
          : todos.isEmpty && updates.isEmpty && listError != null
          ? Center(
              child: StateMessage(
                icon: Icons.cloud_off_outlined,
                title: listError,
                onRetry: outings.retryList,
              ),
            )
          : todos.isEmpty && updates.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 48,
                      color: context.appColors.success,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text('All done!', style: context.text.titleMedium),
                    Text(
                      'Nothing is waiting for you right now.',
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
                // The outings failed but there are updates: say so on top.
                if (listError != null)
                  StateMessage(
                    icon: Icons.cloud_off_outlined,
                    title: listError,
                    onRetry: outings.retryList,
                  ),
                if (todos.isNotEmpty) ...[
                  Text(
                    'Needs you'.toUpperCase(),
                    style: context.text.labelSmall,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < todos.length; i++) ...[
                          if (i > 0) const Divider(),
                          ListTile(
                            leading: CircleAvatar(
                              backgroundColor: context.colors.primaryContainer,
                              foregroundColor:
                                  context.colors.onPrimaryContainer,
                              child: Icon(_iconFor(todos[i].kind), size: 20),
                            ),
                            title: Text(todos[i].title),
                            subtitle: Text(todos[i].subtitle),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.pushNamed(
                              context,
                              Routes.outing,
                              arguments: todos[i].outingId,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (todos.isNotEmpty && updates.isNotEmpty)
                  const SizedBox(height: AppSpacing.lg),
                if (updates.isNotEmpty) ...[
                  Text('Updates'.toUpperCase(), style: context.text.labelSmall),
                  const SizedBox(height: AppSpacing.sm),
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
              ],
            ),
    );
  }

  static IconData _iconFor(TodoKind kind) => switch (kind) {
    TodoKind.invite => Icons.mail_outline,
    TodoKind.vote => Icons.how_to_vote_outlined,
    TodoKind.pickPlace => Icons.place_outlined,
    TodoKind.order => Icons.restaurant_menu,
    TodoKind.closeOrders => Icons.playlist_add_check,
    TodoKind.deposit => Icons.payments_outlined,
    TodoKind.booking => Icons.event_available,
    TodoKind.askAgain => Icons.event_busy,
  };
}

/// One update from the backend. Tapping it opens its page (the outing, the
/// bill, a booking), when it has one.
class _UpdateTile extends StatelessWidget {
  const _UpdateTile({required this.update});

  final AppNotification update;

  @override
  Widget build(BuildContext context) {
    final page = routeFor(update.link);
    final opensPage = page.name != Routes.inbox;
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
