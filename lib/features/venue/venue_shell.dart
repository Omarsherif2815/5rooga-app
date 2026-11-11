import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'bookings_screen.dart';

/// The venue manager's bottom bar: Bookings, Menu and Venue.
class VenueShell extends ConsumerWidget {
  const VenueShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cashToConfirm = ref
        .watch(venueBookingsProvider)
        .map(cashPendingIn)
        .fold(0, (a, b) => a + b);

    Widget bookingsIcon(IconData icon) => Badge(
      isLabelVisible: cashToConfirm > 0,
      label: Text('$cashToConfirm'),
      child: Icon(icon),
    );

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) => navigationShell.goBranch(
          index,
          initialLocation: index == navigationShell.currentIndex,
        ),
        destinations: [
          NavigationDestination(
            icon: bookingsIcon(Icons.event_note_outlined),
            selectedIcon: bookingsIcon(Icons.event_note),
            label: 'Bookings',
            tooltip: cashToConfirm == 0
                ? 'Bookings'
                : 'Bookings, $cashToConfirm cash '
                      '${cashToConfirm == 1 ? 'payment' : 'payments'} to confirm',
          ),
          const NavigationDestination(
            icon: Icon(Icons.restaurant_menu_outlined),
            selectedIcon: Icon(Icons.restaurant_menu),
            label: 'Menu',
          ),
          const NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            selectedIcon: Icon(Icons.storefront),
            label: 'Venue',
          ),
        ],
      ),
    );
  }
}
