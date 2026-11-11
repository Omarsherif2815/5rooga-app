import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';
import 'outing_provider.dart';

/// A short summary of an outing, for lists like "Upcoming".
class OutingSummary {
  const OutingSummary({
    required this.id,
    required this.name,
    required this.venue,
    required this.date,
    required this.stage,
  });

  final String id;
  final String name;

  /// Venue name, sometimes with its area ("The Locked Room, Heliopolis").
  final String venue;

  /// Null while the date is still to be decided.
  final DateTime? date;
  final OutingStage stage;
}

/// An invite to join someone else's outing.
class Invite {
  const Invite({required this.fromName, required this.outing});

  final String fromName;
  final OutingSummary outing;
}

/// Invites and the outings the user has joined (other than the main
/// Friday dinner outing, which lives in [outingProvider]).
class HomeData {
  const HomeData({required this.invites, required this.otherOutings});

  final List<Invite> invites;
  final List<OutingSummary> otherOutings;
}

final homeDataProvider = NotifierProvider<HomeDataController, HomeData>(
  HomeDataController.new,
);

class HomeDataController extends Notifier<HomeData> {
  @override
  HomeData build() => HomeData(
    invites: [
      Invite(
        fromName: 'Mariam',
        outing: OutingSummary(
          id: 'bowling',
          name: 'Bowling night',
          venue: 'Strike Alley Maadi',
          date: DateTime(2026, 11, 14, 18),
          stage: OutingStage.planned,
        ),
      ),
    ],
    otherOutings: [
      OutingSummary(
        id: 'padel',
        name: 'Padel doubles',
        venue: 'Zamalek Smash Padel',
        date: DateTime(2026, 11, 15, 21),
        stage: OutingStage.booked,
      ),
      const OutingSummary(
        id: 'escape',
        name: 'Escape room',
        venue: 'The Locked Room, Heliopolis',
        date: null,
        stage: OutingStage.planned,
      ),
    ],
  );

  /// Accepts an invite: it moves into the upcoming outings.
  void join(Invite invite) {
    state = HomeData(
      invites: [
        for (final i in state.invites)
          if (i.outing.id != invite.outing.id) i,
      ],
      otherOutings: [...state.otherOutings, invite.outing],
    );
  }
}

/// The id used for the main outing in [upcomingProvider].
const mainOutingId = 'friday-dinner';

/// Upcoming outings: dated ones first (soonest first), then the ones
/// whose date is still to be decided.
final upcomingProvider = Provider<List<OutingSummary>>((ref) {
  final outing = ref.watch(outingProvider);
  final others = ref.watch(homeDataProvider).otherOutings;
  final all = [
    OutingSummary(
      id: mainOutingId,
      name: outing.name,
      venue: outing.venueName,
      date: outing.date,
      stage: outing.stage,
    ),
    ...others,
  ];
  all.sort((a, b) {
    if (a.date == null && b.date == null) return 0;
    if (a.date == null) return 1;
    if (b.date == null) return -1;
    return a.date!.compareTo(b.date!);
  });
  return all;
});

/// The current time. Overridden in tests so the greeting is predictable.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
