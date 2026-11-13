import 'package:flutter/material.dart';

/// One tab in a [NavScaffold].
class NavItem {
  const NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.tooltip,
  });

  final Widget icon;
  final Widget selectedIcon;
  final String label;

  /// Read out instead of [label] when set (e.g. "Bookings, 2 cash to confirm").
  final String? tooltip;
}

/// The tabs of a shell: a bottom NavigationBar on phones and a
/// NavigationRail on the left from 600 dp wide (tablets, phones in
/// landscape).
class NavScaffold extends StatelessWidget {
  const NavScaffold({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
    required this.body,
  });

  /// Screens at least this wide get the NavigationRail.
  static const railFrom = 600.0;

  final List<NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= railFrom;
        return Scaffold(
          // The body stays the last child of the Row, so the tabs keep
          // their state when the screen rotates.
          body: Row(
            children: [
              if (wide) ...[
                SafeArea(
                  right: false,
                  child: NavigationRail(
                    selectedIndex: selectedIndex,
                    onDestinationSelected: onSelect,
                    labelType: NavigationRailLabelType.all,
                    destinations: [
                      for (final item in items)
                        NavigationRailDestination(
                          icon: _withTooltip(item, item.icon),
                          selectedIcon: _withTooltip(item, item.selectedIcon),
                          label: Text(item.label),
                        ),
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),
              ],
              Expanded(child: body),
            ],
          ),
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
                  selectedIndex: selectedIndex,
                  onDestinationSelected: onSelect,
                  destinations: [
                    for (final item in items)
                      NavigationDestination(
                        icon: item.icon,
                        selectedIcon: item.selectedIcon,
                        label: item.label,
                        tooltip: item.tooltip,
                      ),
                  ],
                ),
        );
      },
    );
  }

  // NavigationRailDestination has no tooltip of its own.
  static Widget _withTooltip(NavItem item, Widget icon) =>
      item.tooltip == null ? icon : Tooltip(message: item.tooltip, child: icon);
}
