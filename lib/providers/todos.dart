import '../models/models.dart';

/// What kind of thing the user needs to do.
enum TodoKind {
  invite,
  vote,
  pickPlace,
  order,
  closeOrders,
  deposit,
  booking,
  askAgain,
}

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
    TodoKind.closeOrders => 'Close the orders',
    TodoKind.deposit => 'Pay your deposit',
    TodoKind.booking => 'Confirm the booking',
    TodoKind.askAgain => 'Ask the venue again',
  };
}

/// Everything waiting for the current user across [outings]. Shown under
/// "Needs you" at the top of Home.
List<Todo> todosFor(List<Outing> outings) {
  final todos = <Todo>[];
  for (final o in outings) {
    if (o.declined || o.status == OutingStatus.cancelled) continue;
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
        } else if (o.isOrganizer && o.goingIds.every(o.votes.containsKey)) {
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
        } else if (o.isOrganizer && o.goingIds.every(o.hasConfirmedOrder)) {
          // Live, the step waits for friends who haven't answered the
          // invite; only the organizer can move on without them. (In the
          // demo the step has already moved on by then.)
          todos.add(
            Todo(
              kind: TodoKind.closeOrders,
              outingId: o.id,
              title: 'Close the orders for ${o.name}',
              subtitle: o.unansweredCount > 0
                  ? 'Everyone going has ordered. Some friends haven\'t '
                        'answered yet.'
                  : 'Everyone has ordered.',
            ),
          );
        }
      case OutingStage.deposits:
        if (o.hasPendingDeposit(me)) {
          // Sent by InstaPay: nothing to do until the venue confirms it.
        } else if (!o.hasPaidDeposit(me)) {
          todos.add(
            Todo(
              kind: TodoKind.deposit,
              outingId: o.id,
              title: o.paysInFull
                  ? 'Pay your share for ${o.name}'
                  : 'Pay your deposit for ${o.name}',
              subtitle: '${o.prepaymentOf(me).format()} to ${o.venueName}.',
            ),
          );
        } else if (o.isOrganizer && o.goingIds.every(o.hasPaidDeposit)) {
          todos.add(
            Todo(
              kind: TodoKind.booking,
              outingId: o.id,
              title: 'Confirm the booking for ${o.name}',
              subtitle: o.unansweredCount > 0
                  ? 'Everyone going has paid. Some friends haven\'t '
                        'answered yet.'
                  : 'Everyone has paid their deposit.',
            ),
          );
        }
      case OutingStage.request:
        final reason = o.rejectReason;
        if (o.isOrganizer && o.status == OutingStatus.rejected) {
          todos.add(
            Todo(
              kind: TodoKind.askAgain,
              outingId: o.id,
              title: "${o.venueName} can't take you: ask again",
              subtitle: reason == null || reason.isEmpty
                  ? 'Change the date if you need to, then ask again.'
                  : 'They said: $reason',
            ),
          );
        }
      case OutingStage.booked:
      case OutingStage.bill:
        break;
    }
  }
  return todos;
}
