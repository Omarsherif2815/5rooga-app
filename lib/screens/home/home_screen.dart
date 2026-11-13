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
import '../../widgets/avatar_stack.dart';
import '../shell/app_shell.dart';
import '../../widgets/state_message.dart';
import '../../widgets/status_chip.dart';
import '../../widgets/ticket_card.dart';
import '../../widgets/user_load_error.dart';
import 'points_card.dart';

/// Home: greeting, points, invites and upcoming outings.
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
            const _NextUpCard(),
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
    // The same count as the Inbox tab's badge.
    final waiting =
        context.watch<OutingsProvider>().todos.length +
        context.watch<NotificationsProvider>().unreadCount;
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
          tooltip: waiting == 0
              ? 'Notifications'
              : 'Notifications, $waiting waiting for you',
          style: IconButton.styleFrom(
            backgroundColor: context.colors.surface,
            fixedSize: const Size(48, 48),
          ),
          icon: Badge(
            isLabelVisible: waiting > 0,
            label: Text('$waiting'),
            child: const Icon(Icons.notifications_none),
          ),
          onPressed: () => MemberShell.openTab(context, MemberTab.inbox),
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
            _UpcomingRow(outing: outings[i]),
          ],
        ],
      ),
    );
  }
}

class _UpcomingRow extends StatelessWidget {
  const _UpcomingRow({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final date = outing.date;
    final chip = ChipStatus.forOuting(outing.status);
    final place = outing.venue == null
        ? 'Voting on ${outing.candidates.length} places'
        : outing.venueName;

    return MergeSemantics(
      child: InkWell(
        onTap: () =>
            Navigator.pushNamed(context, Routes.outing, arguments: outing.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md + 2,
          ),
          child: Row(
            children: [
              _SmallDateBox(date: date),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      outing.name,
                      style: context.text.bodyLarge?.copyWith(fontSize: 16),
                    ),
                    Text(
                      date == null ? place : '$place · ${Dates.time(date)}',
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              StatusChip(chip),
            ],
          ),
        ),
      ),
    );
  }
}

/// "THU / 12", or "TBD / • •" when the date is not set yet.
class _SmallDateBox extends StatelessWidget {
  const _SmallDateBox({required this.date});

  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    final date = this.date;
    final top = context.text.bodySmall?.copyWith(
      fontWeight: FontWeight.w500,
      height: 1.2,
      color: context.colors.onSurfaceVariant,
    );

    return Semantics(
      label: date == null ? 'Date to be decided' : Dates.short(date),
      excludeSemantics: true,
      child: Container(
        width: 48,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        decoration: BoxDecoration(
          color: context.colors.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Column(
          children: [
            Text(
              date == null ? 'TBD' : Dates.weekdayShort(date).toUpperCase(),
              style: top,
            ),
            Text(
              date == null ? '• •' : '${date.day}',
              style: context.amountStyle(18).copyWith(height: 1.15),
            ),
          ],
        ),
      ),
    );
  }
}

/// The soonest outing that needs something from you, and what it needs.
/// Hidden when nothing is waiting (invites have their own ticket below).
class _NextUpCard extends StatelessWidget {
  const _NextUpCard();

  @override
  Widget build(BuildContext context) {
    final todos = context.watch<OutingsProvider>().todos;
    final upcoming = context.watch<OutingsProvider>().upcoming;
    Outing? outing;
    Todo? todo;
    for (final o in upcoming) {
      final match = todos.where((t) => t.outingId == o.id).firstOrNull;
      if (match != null) {
        outing = o;
        todo = match;
        break;
      }
    }
    if (outing == null || todo == null) return const SizedBox.shrink();
    final date = outing.date;
    final onContainer = context.colors.onPrimaryContainer;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md + 2),
      child: Material(
        color: context.colors.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.pushNamed(
            context,
            Routes.outing,
            arguments: outing!.id,
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Next up'.toUpperCase(),
                        style: context.text.labelSmall?.copyWith(
                          color: onContainer,
                        ),
                      ),
                    ),
                    AvatarStack(members: outing.members, size: 26),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  outing.name,
                  style: context.text.titleLarge?.copyWith(color: onContainer),
                ),
                Text(
                  [
                    outing.venue == null
                        ? 'Voting on ${outing.candidates.length} places'
                        : outing.venueName,
                    if (date != null) Dates.short(date),
                    if (date != null) Dates.time(date),
                  ].join(' · '),
                  style: context.text.bodySmall?.copyWith(color: onContainer),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            todo.action,
                            style: context.text.bodyLarge?.copyWith(
                              color: onContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            todo.subtitle,
                            style: context.text.bodySmall?.copyWith(
                              color: onContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.arrow_forward, color: onContainer),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
