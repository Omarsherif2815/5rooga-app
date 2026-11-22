import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/notifications_provider.dart';
import '../router.dart';
import '../theme/app_theme.dart';

/// The bell that opens the Notifications screen, with an amber count of the
/// unread updates (new booking requests, cash to confirm, a bill closed...).
/// Members have it on Home, venue managers in their tabs' headers.
///
/// It is a 48 dp square with a card fill and a thin border; [onScoreboard]
/// is the version for the navy headers (a light see-through fill).
class NotificationsBell extends StatelessWidget {
  const NotificationsBell({super.key, this.onScoreboard = false});

  final bool onScoreboard;

  @override
  Widget build(BuildContext context) {
    final unread = context.watch<NotificationsProvider>().unreadCount;
    final md = context.matchDay;
    final scheme = context.colors;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          tooltip: unread == 0
              ? 'Notifications'
              : 'Notifications, $unread unread',
          style: IconButton.styleFrom(
            fixedSize: const Size(48, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: onScoreboard
                  ? BorderSide.none
                  : BorderSide(color: scheme.outlineVariant),
            ),
            backgroundColor: onScoreboard
                ? md.onScoreboard.withValues(alpha: .08)
                : scheme.surfaceContainerLowest,
            foregroundColor: onScoreboard ? md.onScoreboard : scheme.onSurface,
          ),
          icon: const Icon(Icons.notifications_outlined),
          onPressed: () => Navigator.pushNamed(context, Routes.notifications),
        ),
        if (unread > 0)
          PositionedDirectional(
            top: 7,
            end: 7,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: md.amber,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    unread > 99 ? '99+' : '$unread',
                    style: context
                        .amountStyle(12, color: MatchDayColors.ink)
                        .copyWith(height: 1),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
