import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/outings_provider.dart';
import '../../providers/todos.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';

/// Inbox: everything waiting for you, across all your outings.
class InboxScreen extends StatelessWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final todos = context.watch<OutingsProvider>().todos;

    return Scaffold(
      appBar: AppBar(title: const Text('Inbox')),
      body: todos.isEmpty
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
                Text('Needs you'.toUpperCase(), style: context.text.labelSmall),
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
                            foregroundColor: context.colors.onPrimaryContainer,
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
            ),
    );
  }

  static IconData _iconFor(TodoKind kind) => switch (kind) {
    TodoKind.invite => Icons.mail_outline,
    TodoKind.vote => Icons.how_to_vote_outlined,
    TodoKind.pickPlace => Icons.place_outlined,
    TodoKind.order => Icons.restaurant_menu,
    TodoKind.deposit => Icons.payments_outlined,
    TodoKind.booking => Icons.event_available,
  };
}
