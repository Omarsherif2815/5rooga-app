import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../widgets/nav_scaffold.dart';
import 'bookings_screen.dart';
import 'my_venue.dart';
import 'venue_menu_screen.dart';
import 'venue_settings_screen.dart';

/// The venue manager's three tabs, in bottom-bar order.
enum VenueTab { bookings, menu, venue }

/// The venue manager's tabs: Bookings, Menu and Venue (a bottom bar on
/// phones, a side rail on tablets).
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
    // The bookings arrive as a stream (live: from the database) that the
    // tabs below read with `bookingsOf`.
    final outings = context.read<OutingsProvider>();
    return StreamProvider<List<Outing>>(
      create: (_) => outings.bookingsStream,
      initialData: outings.bookings,
      builder: (context, _) => _shell(context),
    );
  }

  Widget _shell(BuildContext context) {
    final cashToConfirm = bookingsOf(
      context,
      myVenueId(context),
    ).map(cashPendingIn).fold(0, (a, b) => a + b);

    Widget bookingsIcon(IconData icon) => Badge(
      isLabelVisible: cashToConfirm > 0,
      label: Text('$cashToConfirm'),
      child: Icon(icon),
    );

    return NavScaffold(
      selectedIndex: _tab.index,
      onSelect: (index) => setState(() => _tab = VenueTab.values[index]),
      body: IndexedStack(
        index: _tab.index,
        children: [
          BookingsScreen(
            onFinishMenu: () => setState(() => _tab = VenueTab.menu),
          ),
          const VenueMenuScreen(),
          const VenueSettingsScreen(),
        ],
      ),
      items: [
        NavItem(
          icon: bookingsIcon(Icons.event_note_outlined),
          selectedIcon: bookingsIcon(Icons.event_note),
          label: 'Bookings',
          tooltip: cashToConfirm == 0
              ? 'Bookings'
              : 'Bookings, $cashToConfirm cash '
                    '${cashToConfirm == 1 ? 'payment' : 'payments'} to confirm',
        ),
        const NavItem(
          icon: Icon(Icons.restaurant_menu_outlined),
          selectedIcon: Icon(Icons.restaurant_menu),
          label: 'Menu',
        ),
        const NavItem(
          icon: Icon(Icons.storefront_outlined),
          selectedIcon: Icon(Icons.storefront),
          label: 'Venue',
        ),
      ],
    );
  }
}
