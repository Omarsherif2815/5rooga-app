// Who is going, and when an outing may move on. Works on the raw outing JSON
// from outings/{id}, like the getters in lib/models/outing.dart.
// Sets are stored as {id: true}; a missing map means empty.

// Member ids in display order (by `position`).
function memberIds(outing) {
  const members = outing.members ?? {};
  return Object.keys(members).sort(
    (a, b) => (members[a].position ?? 0) - (members[b].position ?? 0),
  );
}

// Going: the organizer and everyone who joined, minus anyone who declined.
export function goingIds(outing) {
  const joined = outing.joined ?? {};
  const declined = outing.declined ?? {};
  return memberIds(outing).filter(
    (id) => (id === outing.organizerId || joined[id]) && !declined[id],
  );
}

// Awaited: every member who hasn't declined, so an invitee who hasn't
// answered yet still holds the automatic step up (like Outing.awaitedIds).
export function awaitedIds(outing) {
  const declined = outing.declined ?? {};
  return memberIds(outing).filter((id) => !declined[id]);
}

// True when every awaited member has paid their deposit.
export function allDepositsPaid(outing) {
  const paid = outing.depositsPaid ?? {};
  const awaited = awaitedIds(outing);
  return awaited.length > 0 && awaited.every((id) => paid[id] === true);
}

// True when everyone with something to pay in the closed bill has paid
// (online or cash confirmed). A share of 0 (exception, or the deposit
// covered it) counts as settled.
export function allSettled(outing) {
  const shares = outing.closedBill?.shares;
  if (!shares) return false;
  const statuses = outing.paymentStatuses ?? {};
  return Object.entries(shares).every(
    ([id, share]) =>
      (share.toPay ?? 0) <= 0 ||
      statuses[id] === 'paidOnline' ||
      statuses[id] === 'paidCash',
  );
}

// True when the venue has a manager on 5rooga (venueManagers/{venueId} exists).
// `database` is the admin database (from firebaseAdmin.db()).
export async function hasManager(database, venueId) {
  if (!venueId) return false;
  const snap = await database.ref(`venueManagers/${venueId}`).get();
  return snap.exists();
}
