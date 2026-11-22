import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// One tab in a [NavScaffold].
class NavItem {
  const NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.tooltip,
  });

  /// Outlined icon; [selectedIcon] is the filled one, used only for the
  /// open tab.
  final Widget icon;
  final Widget selectedIcon;
  final String label;

  /// Read out instead of [label] when set (e.g. "Bookings, 2 cash to confirm").
  final String? tooltip;
}

/// The tabs of a shell, as the design's "scoreboard strip": a navy bar with
/// condensed capital labels, the open tab in amber with a filled icon and a
/// 4 dp amber line on top. A bottom NavigationBar on phones and a navy
/// NavigationRail on the start side from 600 dp wide (tablets, phones in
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
    final md = context.matchDay;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= railFrom;
        return Scaffold(
          // The body stays the last child of the Row, so the tabs keep
          // their state when the screen rotates.
          body: Row(
            children: [
              if (wide)
                ColoredBox(
                  color: md.scoreboard,
                  child: SafeArea(right: false, child: _rail(context, md)),
                ),
              Expanded(child: body),
            ],
          ),
          bottomNavigationBar: wide ? null : _bar(md),
        );
      },
    );
  }

  Widget _bar(MatchDayColors md) {
    return Stack(
      children: [
        NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: onSelect,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: [
            for (final item in items)
              NavigationDestination(
                icon: item.icon,
                selectedIcon: item.selectedIcon,
                label: item.label.toUpperCase(),
                tooltip: item.tooltip ?? item.label,
              ),
          ],
        ),
        // The amber line on top of the open tab (22% in from each side).
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 4,
          child: IgnorePointer(
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: i == selectedIndex
                        ? FractionallySizedBox(
                            widthFactor: .56,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: md.amber,
                                borderRadius: const BorderRadius.vertical(
                                  bottom: Radius.circular(4),
                                ),
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _rail(BuildContext context, MatchDayColors md) {
    final label = context
        .amountStyle(13, color: md.scoreboardMuted, weight: FontWeight.w600)
        .copyWith(letterSpacing: 13 * .08);
    return NavigationRail(
      backgroundColor: md.scoreboard,
      selectedIndex: selectedIndex,
      onDestinationSelected: onSelect,
      labelType: NavigationRailLabelType.all,
      indicatorColor: Colors.transparent,
      unselectedIconTheme: IconThemeData(color: md.scoreboardMuted),
      selectedIconTheme: IconThemeData(color: md.amber),
      unselectedLabelTextStyle: label,
      selectedLabelTextStyle: label.copyWith(color: md.amber),
      destinations: [
        for (var i = 0; i < items.length; i++)
          NavigationRailDestination(
            icon: _withTooltip(items[i], items[i].icon),
            selectedIcon: _withTooltip(items[i], items[i].selectedIcon),
            label: Text(
              items[i].label.toUpperCase(),
              semanticsLabel: items[i].label,
            ),
          ),
      ],
    );
  }

  // NavigationRailDestination has no tooltip of its own.
  static Widget _withTooltip(NavItem item, Widget icon) =>
      item.tooltip == null ? icon : Tooltip(message: item.tooltip, child: icon);
}
