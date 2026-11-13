// Recording a card payment: payOnline() marks a share or a deposit paid
// (paidOnline, points earned and used, pointsHistory) and moves the outing
// on. Since #19 only the Paymob webhook calls it (api/payments/paymob/
// webhook.js), after Paymob says the card payment went through.
//
// POST /api/payments/online itself is switched off (410 GONE): it used to
// SIMULATE a payment without any money moving. Card payments now start at
// /api/payments/paymob/start.
//
// Paying twice is refused (409 ALREADY_PAID): the share or deposit is
// already marked paid.
import { handle, HttpError } from '../../lib/http.js';
import { pointsEarned } from '../../lib/points.js';
import { notifyEvent } from '../../lib/notify.js';
import { readRequest, checkPayment, buildUpdate, nextStatus } from '../../lib/payments.js';

export default handle(async () => {
  throw new HttpError(
    410,
    'GONE',
    'Card payments now go through Paymob. Update the app and try again.',
  );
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

// 5. Tell people the outing moved on: the organizer hears it's settled.
// (The last deposit books the outing; the venue already accepted it, so
// nobody else needs telling.) The payment is already done, so a failed
// notification is only logged, never returned as an error.
async function notifyMove(database, push, uid, outingId, newStatus, now) {
  if (newStatus !== 'settled') return;
  try {
    await notifyEvent(database, push, uid, { event: 'settled', outingId }, { internal: true, now });
  } catch (e) {
    console.error('notify failed', e);
  }
}
