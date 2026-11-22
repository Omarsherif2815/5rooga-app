import 'package:flutter/material.dart';

import '../../widgets/nav_scaffold.dart';
import '../explore/explore_screen.dart';
import '../home/home_screen.dart';
import '../outings/outings_screen.dart';
import '../profile/profile_screen.dart';

/// The member's four tabs, in bottom-bar order.
enum MemberTab { home, explore, outings, profile }

/// The navigation around the member's four tabs (the navy scoreboard strip
/// at the bottom on phones, a side rail on tablets). Each tab keeps
/// its own scroll position (IndexedStack).
class MemberShell extends StatefulWidget {
  const MemberShell({super.key, this.initialTab = MemberTab.home});

  final MemberTab initialTab;

  @override
  State<MemberShell> createState() => _MemberShellState();
}

class _MemberShellState extends State<MemberShell> {
  late MemberTab _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    return NavScaffold(
      selectedIndex: _tab.index,
      onSelect: (index) => setState(() => _tab = MemberTab.values[index]),
      body: IndexedStack(
        index: _tab.index,
        children: const [
          HomeScreen(),
          ExploreScreen(),
          OutingsScreen(),
          ProfileScreen(),
        ],
      ),
      items: const [
        NavItem(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home),
          label: 'Home',
        ),
        NavItem(
          icon: Icon(Icons.explore_outlined),
          selectedIcon: Icon(Icons.explore),
          label: 'Explore',
        ),
        NavItem(
          icon: Icon(Icons.stadium_outlined),
          selectedIcon: Icon(Icons.stadium),
          label: 'Outings',
        ),
        NavItem(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: 'Profile',
        ),
      ],
    );
  }
}
