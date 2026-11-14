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

// What a venue takes before the booking (change #28): 'none', 'deposit' or
// 'full'. Venues saved before #28 have no paymentPolicy: a deposit then
// means 'deposit'. 'full' needs a pre-order (otherwise there is nothing to
// pay before), like Venue.paysInFull in the app.
export function paymentPolicy(venue = {}) {
  const policy = venue.paymentPolicy ?? ((venue.deposit ?? 0) > 0 ? 'deposit' : 'none');
  if (policy === 'full' && venue.needsPreorder !== true) return 'none';
  return policy;
}

// True when every awaited member has paid their deposit. At a venue that
// takes full payment, someone with nothing to pay (`prepay` 0 or missing,
// e.g. a birthday) counts as paid, like Outing.hasPaidDeposit in the app.
export function allDepositsPaid(outing) {
  const paid = outing.depositsPaid ?? {};
  const full = paymentPolicy(outing.venue) === 'full';
  const done = (id) => paid[id] === true || (full && (outing.prepay?.[id] ?? 0) <= 0);
  const awaited = awaitedIds(outing);
  return awaited.length > 0 && awaited.every(done);
}

// True when everyone with something to pay in the closed bill has paid
// (by card, or cash / InstaPay the venue confirmed). A share of 0 (exception, or the deposit
// covered it) counts as settled.
export function allSettled(outing) {
  const shares = outing.closedBill?.shares;
  if (!shares) return false;
  const statuses = outing.paymentStatuses ?? {};
  return Object.entries(shares).every(
    ([id, share]) =>
      (share.toPay ?? 0) <= 0 ||
      ['paidOnline', 'paidCash', 'paidInstapay'].includes(statuses[id]),
  );
}
