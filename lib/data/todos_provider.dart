import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';
import 'outings_provider.dart';

/// What kind of thing the user needs to do.
enum TodoKind { invite, vote, pickPlace, order, deposit, booking }

/// One thing waiting for the current user.
class Todo {
  const Todo({
    required this.kind,
    required this.outingId,
    required this.title,
    required this.subtitle,
  });

  final TodoKind kind;
  final String outingId;
  final String title;
  final String subtitle;

  /// The action on its own, for places where the outing name is already
  /// shown (e.g. the Next up card).
  String get action => switch (kind) {
    TodoKind.invite => 'Join or decline',
    TodoKind.vote => 'Vote on a place',
    TodoKind.pickPlace => 'Pick the place',
    TodoKind.order => 'Order from the menu',
    TodoKind.deposit => 'Pay your deposit',
    TodoKind.booking => 'Confirm the booking',
  };
}

/// Everything waiting for the current user, across all outings. Shown in
/// the Inbox, and counted on its badge.
final todosProvider = Provider<List<Todo>>((ref) {
  final todos = <Todo>[];
  for (final o in ref.watch(outingsProvider)) {
    if (o.declined) continue;
    final me = o.currentUserId;
    final organizer = o.member(o.organizerId).name;

    if (!o.hasJoined) {
      todos.add(
        Todo(
          kind: TodoKind.invite,
          outingId: o.id,
          title: '$organizer invited you to ${o.name}',
          subtitle: 'Open it to see the plan and join.',
        ),
      );
      continue;
    }

    switch (o.stage) {
      case OutingStage.vote:
        if (!o.votes.containsKey(me)) {
          todos.add(
            Todo(
              kind: TodoKind.vote,
              outingId: o.id,
              title: 'Vote on a place for ${o.name}',
              subtitle: '${o.candidates.length} places to choose from.',
            ),
          );
        } else if (o.isOrganizer && o.votes.length == o.members.length) {
          todos.add(
            Todo(
              kind: TodoKind.pickPlace,
              outingId: o.id,
              title: 'Everyone voted on ${o.name}',
              subtitle: '${o.leadingVenue.name} is leading. Pick the place.',
            ),
          );
        }
      case OutingStage.order:
        if (!o.hasConfirmedOrder(me)) {
          todos.add(
            Todo(
              kind: TodoKind.order,
              outingId: o.id,
              title: 'Order for ${o.name}',
              subtitle: '${o.likelyVenue.name} asks everyone to order ahead.',
            ),
          );
        }
      case OutingStage.deposits:
        if (!o.hasPaidDeposit(me)) {
          todos.add(
            Todo(
              kind: TodoKind.deposit,
              outingId: o.id,
              title: 'Pay your deposit for ${o.name}',
              subtitle: '${o.depositAmount.format()} to ${o.venueName}.',
            ),
          );
        } else if (o.isOrganizer &&
            o.members.every((m) => o.hasPaidDeposit(m.id))) {
          todos.add(
            Todo(
              kind: TodoKind.booking,
              outingId: o.id,
              title: 'Confirm the booking for ${o.name}',
              subtitle: 'Everyone has paid their deposit.',
            ),
          );
        }
      case OutingStage.booked:
      case OutingStage.bill:
        break;
    }
  }
  return todos;
});
