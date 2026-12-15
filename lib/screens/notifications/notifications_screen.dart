import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../models/models.dart';
import '../../providers/notifications_provider.dart';
import '../../providers/user_provider.dart';
import '../../router.dart';
import '../../services/deep_links.dart';
import '../../theme/app_theme.dart';
import '../../widgets/state_message.dart';

/// Notifications: every update the backend sent this user (booking
/// accepted, bill closed, cash confirmed, a friend request...), newest
/// first. Opened from the bell on Home (or, for a venue manager, the bell
/// on their tabs: booking requests, payments to confirm...).
///
/// Unread updates are listed under "New" with an amber marker; the rest
/// under "Earlier". "Mark all as read" in the top bar (#32) marks them all
/// read, which clears the bell's count. The demo has none.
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
    final fresh = [
      for (final u in updates)
        if (notifications.isUnread(u)) u,
    ];
    final earlier = [
      for (final u in updates)
        if (!notifications.isUnread(u)) u,
    ];
    final now = context.read<Clock>().now();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(
          'NOTIFICATIONS',
          semanticsLabel: 'Notifications',
          style: context.amountStyle(30).copyWith(height: 1),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              textStyle: context.text.bodyLarge?.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            onPressed: notifications.unreadCount == 0
                ? null
                : notifications.markAllRead,
            child: const Text('Mark all as read'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          if (updates.isEmpty)
            const StateMessage(
              icon: Icons.notifications_none,
              title: 'No notifications',
              text:
                  'Updates about your outings and bookings will show up here.',
            ),
          if (fresh.isNotEmpty) ...[
            Row(
              children: [
                Text('NEW', style: context.overline()),
                const SizedBox(width: 8),
                _NewCount(fresh.length),
              ],
            ),
            const SizedBox(height: 8),
            _Group(updates: fresh, unread: true, now: now),
          ],
          if (fresh.isNotEmpty && earlier.isNotEmpty)
            const SizedBox(height: 14),
          if (earlier.isNotEmpty) ...[
            Text('EARLIER', style: context.overline()),
            const SizedBox(height: 8),
            _Group(updates: earlier, unread: false, now: now),
          ],
        ],
      ),
    );
  }
}

/// The amber "3 NEW" chip next to the "New" heading.
class _NewCount extends StatelessWidget {
  const _NewCount(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: context.matchDay.amber,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$count NEW',
        semanticsLabel: '$count new',
        style: context
            .amountStyle(13, color: MatchDayColors.ink, weight: FontWeight.w600)
            .copyWith(letterSpacing: 13 * .06),
      ),
    );
  }
}

/// A bordered group of updates with dividers between them.
class _Group extends StatelessWidget {
  const _Group({
    required this.updates,
    required this.unread,
    required this.now,
  });

  final List<AppNotification> updates;
  final bool unread;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return Material(
      color: scheme.surfaceContainerLowest,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Column(
        children: [
          for (var i = 0; i < updates.length; i++) ...[
            if (i > 0) const Divider(indent: 16, endIndent: 16),
            _UpdateRow(update: updates[i], unread: unread, now: now),
          ],
        ],
      ),
    );
  }
}

/// The tinted icon tile's look for each kind of update: good news green,
/// bad news red, money amber, waiting orange, the rest the brand green.
enum _Tone { brand, ok, warn, error, amber }

(IconData, _Tone) _lookOf(String event) => switch (event) {
  'bookingAccepted' => (Icons.event_available, _Tone.ok),
  'cashConfirmed' || 'settled' => (Icons.check_circle_outline, _Tone.ok),
  'friendAccepted' => (Icons.group_outlined, _Tone.ok),
  'bookingRejected' || 'cancelled' => (Icons.block, _Tone.error),
  'memberDeclined' => (Icons.person_remove_outlined, _Tone.error),
  'billClosed' => (Icons.receipt_long_outlined, _Tone.amber),
  'cashPending' => (Icons.schedule, _Tone.warn),
  'invited' => (Icons.mail_outline, _Tone.brand),
  'voteOpened' => (Icons.how_to_vote_outlined, _Tone.brand),
  'placeChosen' => (Icons.place_outlined, _Tone.brand),
  'bookingRequested' => (Icons.event_note_outlined, _Tone.brand),
  'friendRequest' => (Icons.person_add_outlined, _Tone.brand),
  _ => (Icons.notifications_none, _Tone.brand),
};

/// "4 MIN", "1 H", "SUN" (this week), or "2 NOV".
String _ago(DateTime at, DateTime now) {
  final local = at.toLocal();
  final diff = now.difference(local);
  if (diff.inMinutes < 1) return 'Now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min';
  if (diff.inHours < 24) return '${diff.inHours} h';
  if (diff.inDays < 7) return Dates.weekdayShort(local);
  return '${local.day} ${Dates.monthShort(local)}';
}

/// One update: a tinted icon, its title and text, when it came, and an
/// amber marker while it is [unread]. Tapping it opens its page (the
/// outing, the bill, a booking) when it has one.
class _UpdateRow extends StatelessWidget {
  const _UpdateRow({
    required this.update,
    required this.unread,
    required this.now,
  });

  final AppNotification update;
  final bool unread;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final scheme = context.colors;
    final page = routeFor(update.link);
    final opensPage = page.name != Routes.notifications;
    final (icon, tone) = _lookOf(update.event);
    final (Color tint, Color ink) = switch (tone) {
      _Tone.brand => (scheme.primaryContainer, scheme.onPrimaryContainer),
      _Tone.ok => (md.okTint, md.ok),
      _Tone.warn => (md.warnTint, md.warn),
      _Tone.error => (md.errTint, md.err),
      _Tone.amber => (md.amberTint, md.amberText),
    };
    final when = _ago(update.at, now);

    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 58),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 20, color: ink),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    update.title,
                    style: context.text.bodyLarge?.copyWith(
                      fontWeight: unread ? FontWeight.w500 : FontWeight.w400,
                    ),
                  ),
                  if (update.body.isNotEmpty)
                    Text(
                      update.body,
                      style: context.text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  when.toUpperCase(),
                  semanticsLabel: when,
                  style: context.amountStyle(
                    14,
                    color: scheme.onSurfaceVariant,
                    weight: FontWeight.w500,
                  ),
                ),
                if (unread) ...[
                  const SizedBox(height: 4),
                  // The marker says "New" to screen readers: never colour
                  // alone.
                  Semantics(
                    label: 'New',
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: md.amber,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );

    return MergeSemantics(
      child: InkWell(
        onTap: () {
          context.read<NotificationsProvider>().markRead(update.id);
          if (opensPage) {
            Navigator.pushNamed(context, page.name!, arguments: page.arguments);
          }
        },
        child: row,
      ),
    );
  }
}
