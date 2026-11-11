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

  /// Adds a new dish. The [draft]'s id is replaced with a new one.
  void addMenuItem(String venueId, MenuItem draft) {
    _added++;
    final item = MenuItem(
      id: 'added-$_added',
      name: draft.name,
      price: draft.price,
      section: draft.section,
      description: draft.description,
      tags: draft.tags,
      available: draft.available,
      photoPath: draft.photoPath,
    );
    _update(venueId, (v) => v.copyWith(menu: [...v.menu, item]));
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

  void setAvailable(String venueId, String itemId, bool available) {
    _update(
      venueId,
      (v) => v.copyWith(
        menu: [
          for (final m in v.menu)
            if (m.id == itemId) m.copyWith(available: available) else m,
        ],
      ),
    );
  }

  /// Removes a dish and returns where it was, so it can be put back (Undo).
  int removeMenuItem(String venueId, String itemId) {
    final index = state
        .firstWhere((v) => v.id == venueId)
        .menu
        .indexWhere((m) => m.id == itemId);
    _update(
      venueId,
      (v) => v.copyWith(
        menu: [
          for (final m in v.menu)
            if (m.id != itemId) m,
        ],
      ),
    );
    return index;
  }

  /// Puts a removed dish back where it was.
  void restoreMenuItem(String venueId, MenuItem item, int index) {
    _update(venueId, (v) {
      final menu = [...v.menu];
      menu.insert(index.clamp(0, menu.length), item);
      return v.copyWith(menu: menu);
    });
  }
}
