import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/money.dart';
import 'fake_data.dart';
import 'models.dart';

/// The venue the demo venue manager runs. Until sign-in exists, the venue
/// side of the app always shows this one.
const managedVenueId = 'cafe-nile';

/// Every place in the app, as their managers last set them up.
///
/// Outings keep their own copy of a venue from when they were planned, so
/// changing a price here does not change orders already placed.
final venuesProvider = NotifierProvider<VenuesController, List<Venue>>(
  VenuesController.new,
);

/// One venue by id.
final venueProvider = Provider.family<Venue, String>(
  (ref, id) => ref.watch(venuesProvider).firstWhere((v) => v.id == id),
);

class VenuesController extends Notifier<List<Venue>> {
  var _added = 0;

  @override
  List<Venue> build() => FakeData.venues;

  void _update(String venueId, Venue Function(Venue) change) {
    state = [
      for (final v in state)
        if (v.id == venueId) change(v) else v,
    ];
  }

  void setNeedsPreorder(String venueId, bool value) =>
      _update(venueId, (v) => v.copyWith(needsPreorder: value));

  /// Zero means no deposit.
  void setDeposit(String venueId, Money deposit) =>
      _update(venueId, (v) => v.copyWith(deposit: deposit));

  void addMenuItem(
    String venueId, {
    required String name,
    required Money price,
  }) {
    _added++;
    _update(
      venueId,
      (v) => v.copyWith(
        menu: [
          ...v.menu,
          MenuItem(id: 'added-$_added', name: name, price: price),
        ],
      ),
    );
  }

  void updateMenuItem(String venueId, MenuItem item) {
    _update(
      venueId,
      (v) => v.copyWith(
        menu: [
          for (final m in v.menu)
            if (m.id == item.id) item else m,
        ],
      ),
    );
  }

  void removeMenuItem(String venueId, String itemId) {
    _update(
      venueId,
      (v) => v.copyWith(
        menu: [
          for (final m in v.menu)
            if (m.id != itemId) m,
        ],
      ),
    );
  }
}
