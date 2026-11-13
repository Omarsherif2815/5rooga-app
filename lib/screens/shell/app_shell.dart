import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/notifications_provider.dart';
import '../../providers/outings_provider.dart';
import '../../widgets/nav_scaffold.dart';
import '../explore/explore_screen.dart';
import '../home/home_screen.dart';
import '../inbox/inbox_screen.dart';
import '../profile/profile_screen.dart';

/// The member's four tabs, in bottom-bar order.
enum MemberTab { home, explore, inbox, profile }

/// The navigation around the member's four tabs (a bottom bar on phones,
/// a side rail on tablets). Each tab keeps
/// its own scroll position (IndexedStack).
class MemberShell extends StatefulWidget {
  const MemberShell({super.key, this.initialTab = MemberTab.home});

  final MemberTab initialTab;

  /// Switches to [tab] from anywhere inside the shell (e.g. the bell on
  /// Home opens the Inbox).
  static void openTab(BuildContext context, MemberTab tab) {
    context.findAncestorStateOfType<_MemberShellState>()?._select(tab);
  }

  @override
  State<MemberShell> createState() => _MemberShellState();
}

class _MemberShellState extends State<MemberShell> {
  late MemberTab _tab = widget.initialTab;

  @override
  void initState() {
    super.initState();
    if (_tab == MemberTab.inbox) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _inboxOpened());
    }
  }

  void _select(MemberTab tab) {
    setState(() => _tab = tab);
    if (tab == MemberTab.inbox) _inboxOpened();
  }

  /// Opening the Inbox reads the newest updates and marks them as seen.
  void _inboxOpened() {
    if (mounted) context.read<NotificationsProvider>().markSeen();
  }

  @override
  Widget build(BuildContext context) {
    // The to-dos plus the updates the user hasn't seen yet.
    final waiting =
        context.watch<OutingsProvider>().todos.length +
        context.watch<NotificationsProvider>().unreadCount;

    Widget inboxIcon(IconData icon) => Badge(
      isLabelVisible: waiting > 0,
      label: Text('$waiting'),
      child: Icon(icon),
    );

    return NavScaffold(
      selectedIndex: _tab.index,
      onSelect: (index) => _select(MemberTab.values[index]),
      body: IndexedStack(
        index: _tab.index,
        children: const [
          HomeScreen(),
          ExploreScreen(),
          InboxScreen(),
          ProfileScreen(),
        ],
      ),
      items: [
        const NavItem(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home),
          label: 'Home',
        ),
        const NavItem(
          icon: Icon(Icons.explore_outlined),
          selectedIcon: Icon(Icons.explore),
          label: 'Explore',
        ),
        NavItem(
          icon: inboxIcon(Icons.inbox_outlined),
          selectedIcon: inboxIcon(Icons.inbox),
          label: 'Inbox',
          tooltip: waiting == 0
              ? 'Inbox, nothing waiting'
              : 'Inbox, $waiting waiting for you',
        ),
        const NavItem(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: 'Profile',
        ),
      ],
    );
  }
}
