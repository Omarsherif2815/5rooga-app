import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'fake_data.dart';
import 'models.dart';

/// The outing shown on the Outing and Bill screens. Fake data for now;
/// both screens read it from here, so a change on one shows on the other.
final outingProvider = NotifierProvider<OutingController, Outing>(
  OutingController.new,
);

class OutingController extends Notifier<Outing> {
  @override
  Outing build() => FakeData.fridayDinner;

  /// Fake payment of the current user's deposit.
  void payMyDeposit() {
    final me = state.currentUserId;
    if (state.hasPaidDeposit(me)) return;
    state = state.copyWith(depositsPaid: {...state.depositsPaid, me});
  }
}
