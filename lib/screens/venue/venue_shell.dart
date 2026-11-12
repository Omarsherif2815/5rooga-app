import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/outings_provider.dart';
import '../../providers/venues_provider.dart';
import 'bookings_screen.dart';
import 'venue_menu_screen.dart';
import 'venue_settings_screen.dart';

/// The venue manager's three tabs, in bottom-bar order.
enum VenueTab { bookings, menu, venue }

/// The venue manager's bottom bar: Bookings, Menu and Venue.
class VenueShell extends StatefulWidget {
  const VenueShell({super.key, this.initialTab = VenueTab.bookings});

  final VenueTab initialTab;

  @override
  State<VenueShell> createState() => _VenueShellState();
}

class _VenueShellState extends State<VenueShell> {
  late VenueTab _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    final cashToConfirm = context
        .watch<OutingsProvider>()
        .bookingsAt(managedVenueId)
        .map(cashPendingIn)
        .fold(0, (a, b) => a + b);

    Widget bookingsIcon(IconData icon) => Badge(
      isLabelVisible: cashToConfirm > 0,
      label: Text('$cashToConfirm'),
      child: Icon(icon),
    );

    return Scaffold(
      body: IndexedStack(
        index: _tab.index,
        children: const [
          BookingsScreen(),
          VenueMenuScreen(),
          VenueSettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab.index,
        onDestinationSelected: (index) =>
            setState(() => _tab = VenueTab.values[index]),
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
