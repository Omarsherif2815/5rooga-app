import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/outings_provider.dart';
import '../explore/explore_screen.dart';
import '../home/home_screen.dart';
import '../inbox/inbox_screen.dart';
import '../profile/profile_screen.dart';

/// The member's four tabs, in bottom-bar order.
enum MemberTab { home, explore, inbox, profile }

/// The bottom navigation bar around the member's four tabs. Each tab keeps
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

  void _select(MemberTab tab) => setState(() => _tab = tab);

  @override
  Widget build(BuildContext context) {
    final waiting = context.watch<OutingsProvider>().todos.length;

    Widget inboxIcon(IconData icon) => Badge(
      isLabelVisible: waiting > 0,
      label: Text('$waiting'),
      child: Icon(icon),
    );

    return Scaffold(
      body: IndexedStack(
        index: _tab.index,
        children: const [
          HomeScreen(),
          ExploreScreen(),
          InboxScreen(),
          ProfileScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab.index,
        onDestinationSelected: (index) => _select(MemberTab.values[index]),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          const NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: 'Explore',
          ),
          NavigationDestination(
            icon: inboxIcon(Icons.inbox_outlined),
            selectedIcon: inboxIcon(Icons.inbox),
            label: 'Inbox',
            tooltip: waiting == 0
                ? 'Inbox, nothing waiting'
                : 'Inbox, $waiting waiting for you',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
