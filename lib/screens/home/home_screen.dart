import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../models/models.dart';
import '../../providers/notifications_provider.dart';
import '../../providers/outings_provider.dart';
import '../../providers/todos.dart';
import '../../providers/user_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/state_message.dart';
import '../../widgets/outing_row.dart';
import '../../widgets/ticket_card.dart';
import '../../widgets/user_load_error.dart';
import 'points_card.dart';

/// Home: greeting, what needs you, points, invites and upcoming outings.
/// The bell opens the Notifications screen.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>();
    final outings = context.watch<OutingsProvider>();
    final invites = outings.invites;
    final upcoming = outings.upcoming;
    final listError = outings.listError;
    final now = context.read<Clock>().now();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.md,
            AppSpacing.screen,
            AppSpacing.xl,
          ),
          children: [
            _Header(greeting: greetingFor(now), name: user.user.firstName),
            const SizedBox(height: AppSpacing.lg),
            const UserLoadError(),
            const _NeedsYouCard(),
            PointsCard(
              points: user.points,
              onTap: () => Navigator.pushNamed(context, Routes.rewards),
            ),
            const SizedBox(height: AppSpacing.md + 2),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
              ),
              onPressed: () => Navigator.pushNamed(context, Routes.newOuting),
              icon: const Icon(Icons.add),
              label: const Text('New outing'),
            ),
            for (final invite in invites) ...[
              const SizedBox(height: AppSpacing.md + 2),
              _InviteTicket(outing: invite),
            ],
            const SizedBox(height: AppSpacing.xl),
            Text('Upcoming', style: context.text.titleLarge),
            const SizedBox(height: AppSpacing.md),
            if (upcoming.isEmpty && outings.listLoading)
              const LoadingMessage('Loading your outings')
            else if (upcoming.isEmpty && listError != null)
              StateMessage(
                icon: Icons.cloud_off_outlined,
                title: listError,
                onRetry: outings.retryList,
              )
            else if (upcoming.isEmpty)
              Text(
                'No outings yet. Tap "New outing" to plan one.',
                style: context.text.bodySmall,
              )
            else
              _UpcomingCard(outings: upcoming),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.greeting, required this.name});

  final String greeting;
  final String name;

  @override
  Widget build(BuildContext context) {
    final unread = context.watch<NotificationsProvider>().unreadCount;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                greeting,
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              Text(name, style: context.text.headlineMedium),
            ],
          ),
        ),
        IconButton(
          tooltip: unread == 0
              ? 'Notifications'
              : 'Notifications, $unread unread',
          style: IconButton.styleFrom(
            backgroundColor: context.colors.surface,
            fixedSize: const Size(48, 48),
          ),
          icon: Badge(
            isLabelVisible: unread > 0,
            label: Text('$unread'),
            child: const Icon(Icons.notifications_none),
          ),
          onPressed: () => Navigator.pushNamed(context, Routes.notifications),
        ),
      ],
    );
  }
}

/// An invite, cut like a ticket before the Join button. Tapping the left
/// part opens the outing so you can see it before joining.
class _InviteTicket extends StatelessWidget {
  const _InviteTicket({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final date = outing.date;
    final from = outing.member(outing.organizerId).name;
    return TicketCard.sideways(
      first: InkWell(
        onTap: () =>
            Navigator.pushNamed(context, Routes.outing, arguments: outing.id),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Invite · $from'.toUpperCase(),
                style: context.text.labelSmall?.copyWith(
                  color: context.colors.primary,
                ),
              ),
              const SizedBox(height: 2),
              Text(outing.name, style: context.text.titleLarge),
              Text(
                date == null
                    ? outing.venueName
                    : '${outing.venueName} · '
                          '${Dates.weekdayShort(date)} ${Dates.time(date)}',
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
      second: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Center(
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(64, AppSizes.minTouchTarget),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            ),
            onPressed: () {
              final actions = context.read<OutingsProvider>();
              actions.join(outing.id);
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text('You joined ${outing.name}.'),
                    action: SnackBarAction(
                      label: 'Undo',
                      onPressed: () => actions.unjoin(outing.id),
                    ),
                  ),
                );
            },
            child: Text('Join', semanticsLabel: 'Join ${outing.name}'),
          ),
        ),
      ),
    );
  }
}

class _UpcomingCard extends StatelessWidget {
  const _UpcomingCard({required this.outings});

  final List<Outing> outings;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < outings.length; i++) ...[
            if (i > 0) const Divider(),
            OutingRow(outing: outings[i]),
          ],
        ],
      ),
    );
  }
}

/// "Needs you": everything waiting for the user across their outings (a
/// vote, an order, a deposit...), at the top of Home. Invites are left out:
/// they have their own tickets with a Join button. Hidden when nothing is
/// waiting.
class _NeedsYouCard extends StatelessWidget {
  const _NeedsYouCard();

  @override
  Widget build(BuildContext context) {
    final todos = [
      for (final t in context.watch<OutingsProvider>().todos)
        if (t.kind != TodoKind.invite) t,
    ];
    if (todos.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md + 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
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
    TodoKind.closeOrders => Icons.playlist_add_check,
    TodoKind.deposit => Icons.payments_outlined,
    TodoKind.booking => Icons.event_available,
    TodoKind.askAgain => Icons.event_busy,
  };
}
