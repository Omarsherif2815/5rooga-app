import 'package:rooga/models/models.dart';
import 'package:rooga/services/fake_data.dart';

/// Test-only outings. `FakeData.outings` stays the four outings it has
/// (Home, the Inbox counts and the venue badge depend on it), so states
/// the demo never reaches on its own live here.

/// Id of [lunchRequest].
const lunchId = 'lunch-request';

/// Lunch at Café Nile, planned and waiting for the venue to accept it:
/// everyone going has ordered. Nobody pays before the venue accepts
/// (change #20), so the deposits are paid only in the later states.
///
/// By default Youssef (the current user) organises it; pass
/// [organizerId] `'sara'` to see it as an ordinary member. Pass [status]
/// and [rejectReason] for the other booking states.
Outing lunchRequest({
  String organizerId = 'youssef',
  OutingStatus status = OutingStatus.pendingVenue,
  String? rejectReason,
}) => Outing(
  id: lunchId,
  name: 'Team lunch',
  date: DateTime(2026, 11, 19, 13),
  organizerId: organizerId,
  status: status,
  rejectReason: rejectReason,
  members: const [FakeData.youssef, FakeData.sara, FakeData.omar],
  currentUserId: FakeData.youssef.id,
  candidates: const [FakeData.cafeNile],
  venue: FakeData.cafeNile,
  orders: const {
    'youssef': {'grill': 1},
    'sara': {'shawarma': 1},
    'omar': {'pasta': 1},
  },
  ordersConfirmed: const {'youssef', 'sara', 'omar'},
  depositsPaid:
      status == OutingStatus.pendingVenue || status == OutingStatus.rejected
      ? const {}
      : const {'youssef', 'sara', 'omar'},
);

/// The demo's outings plus [extra].
List<Outing> demoOutingsWith(Outing extra) => [...FakeData.outings, extra];
