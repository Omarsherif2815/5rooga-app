// POST /api/payments/online: pay a share or a deposit online.
// SIMULATED: no gateway is called and no money moves. The server checks the
// amount and records the payment as if a gateway had approved it.
//
// Request: { outingId, kind: "share" | "deposit", amount, pointsUsed }
// 200:     { ok, status: "paidOnline", amount, pointsUsed, pointsEarned, balance, outingStatus }
//
// Paying twice is refused (409 ALREADY_PAID): the share or deposit is
// already marked paid.
import { handle, HttpError } from '../../lib/http.js';
import { db, messaging, requireUser } from '../../lib/firebaseAdmin.js';
import { pointsEarned } from '../../lib/points.js';
import { notifyEvent } from '../../lib/notify.js';
import { rejectIfClosed } from '../../lib/hours.js';
import { readRequest, checkPayment, buildUpdate, nextStatus } from '../../lib/payments.js';

export default handle(async (req, body) => {
  const uid = await requireUser(req);
  return payOnline(db(), uid, body, new Date(), messaging());
});

// The whole payment. `database` is the admin database and `push` the admin
// messaging for notifications (fakes in tests; without `push` only the inbox is written).
export async function payOnline(database, uid, body, now = new Date(), push = null) {
  const request = readRequest(body);
  const { outingId, kind, pointsUsed } = request;
  const outingRef = database.ref(`outings/${outingId}`);
  const pointsRef = database.ref(`loyalty/${uid}/points`);

  // 1. Read the outing and the caller's points.
  const outing = (await outingRef.get()).val();
  if (!outing) throw new HttpError(404, 'NOT_FOUND', "This outing doesn't exist.");
  const balance = (await pointsRef.get()).val() ?? 0;

  // 2. Check that the caller may pay this now and that the amount is right.
  const amount = checkPayment(outing, uid, request, balance);
  const earned = pointsEarned(amount);

  // 3. One atomic multi-path update: marked paid, points history, balance.
  const payment = { amount, pointsUsed, pointsEarned: earned, at: now.toISOString() };
  await database.ref().update(buildUpdate(outingId, outing, uid, kind, payment));

  // 4. Move the outing on if this was the last payment. The transaction
  // only moves it from the expected status, so two last payers can't both do it.
  const fresh = (await outingRef.get()).val();
  const move = nextStatus(fresh, kind);
  let outingStatus = fresh.status;
  if (move) {
    let moved = false;
    await database.ref(`outings/${outingId}/status`).transaction((current) => {
      moved = current === move.from;
      return moved ? move.to : current;
    });
    if (moved) {
      outingStatus = move.to;
      if (move.to === 'settled') await outingRef.update({ isLive: false });
      await notifyMove(database, push, uid, outingId, move.to, now);
    }
  }

  return {
    ok: true,
    status: 'paidOnline',
    amount,
    pointsUsed,
    pointsEarned: earned,
    balance: (await pointsRef.get()).val() ?? 0,
    outingStatus,
  };
}

// 5. Tell people the outing moved on: the venue manager gets the booking
// request, the organizer hears it's settled. The payment is already done,
// so a failed notification is only logged, never returned as an error.
async function notifyMove(database, push, uid, outingId, newStatus, now) {
  let event = { pendingVenue: 'bookingRequested', settled: 'settled' }[newStatus];
  if (!event) return;
  try {
    // A booking request outside the venue's working hours is turned down at once.
    if (event === 'bookingRequested' && (await rejectIfClosed(database, outingId))) {
      event = 'bookingRejected';
      uid = null; // sent by the server, so the payer hears it too
    }
    await notifyEvent(database, push, uid, { event, outingId }, { internal: true, now });
  } catch (e) {
    console.error('notify failed', e);
  }
}
