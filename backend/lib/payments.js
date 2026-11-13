// Card payments: the checks and the database update. Pure functions used by
// api/payments/paymob/start.js (before Paymob's page opens) and, through
// payOnline() in api/payments/online.js, by the Paymob webhook, so they can
// be tested without Firebase.
// Money is int piastres (1 EGP = 100 piastres).
import { ServerValue } from 'firebase-admin/database';
import { HttpError } from './http.js';
import { discountFor, redeemable, POINTS_PER_BLOCK } from './points.js';
import { goingIds, allDepositsPaid, allSettled } from './outingFlow.js';

// Ids become database keys, so only safe characters (push ids use - and _).
const SAFE_ID = /^[A-Za-z0-9_-]{1,64}$/;

// Checks the request body shape. Returns the fields, or throws 400.
export function readRequest(body) {
  const { outingId, kind, amount, pointsUsed = 0 } = body;
  const ok =
    SAFE_ID.test(outingId ?? '') &&
    (kind === 'share' || kind === 'deposit') &&
    Number.isInteger(amount) &&
    Number.isInteger(pointsUsed) &&
    pointsUsed >= 0;
  if (!ok) {
    throw new HttpError(
      400,
      'BAD_INPUT',
      'Send outingId, kind ("share" or "deposit"), amount and pointsUsed.',
    );
  }
  return { outingId, kind, amount, pointsUsed };
}

// Checks that `uid` may pay this now and that `amount` is right.
// `balance` is the caller's points. Returns the expected amount, or throws.
export function checkPayment(outing, uid, { kind, amount, pointsUsed }, balance) {
  if (!goingIds(outing).includes(uid)) {
    throw new HttpError(403, 'NOT_A_MEMBER', "You're not going on this outing.");
  }

  let expected;
  if (kind === 'share') {
    if (outing.status !== 'billClosed') {
      throw new HttpError(409, 'WRONG_STATE', "The bill isn't open for payment.");
    }
    if (outing.paymentStatuses?.[uid]) {
      throw new HttpError(409, 'ALREADY_PAID', 'You already paid your share.');
    }
    checkBill(outing.closedBill);
    const share = outing.closedBill.shares[uid]?.toPay ?? 0;
    if (share <= 0) {
      throw new HttpError(409, 'NOTHING_TO_PAY', 'You have nothing left to pay.');
    }
    if (pointsUsed % POINTS_PER_BLOCK !== 0) {
      throw new HttpError(400, 'BAD_POINTS', 'Points are used in blocks of 100.');
    }
    if (pointsUsed > redeemable(share, balance)) {
      throw new HttpError(409, 'NOT_ENOUGH_POINTS', "You can't use that many points.");
    }
    expected = share - discountFor(pointsUsed);
  } else {
    if (outing.status !== 'deposits') {
      throw new HttpError(409, 'WRONG_STATE', "Deposits aren't open for this outing.");
    }
    if (outing.depositsPaid?.[uid]) {
      throw new HttpError(409, 'ALREADY_PAID', 'You already paid your deposit.');
    }
    if (pointsUsed !== 0) {
      throw new HttpError(400, 'BAD_POINTS', "Points can't be used on a deposit.");
    }
    expected = outing.venue?.deposit ?? 0;
    if (expected <= 0) {
      throw new HttpError(409, 'NOTHING_TO_PAY', 'This venue has no deposit.');
    }
  }

  if (amount !== expected) {
    throw new HttpError(422, 'AMOUNT_MISMATCH', 'Your share changed.', {
      expectedAmount: expected,
    });
  }
  return expected;
}

// Sanity check of the bill the organizer's app closed: the shares add up
// to what is left to pay. A share can be negative (someone who pays 0, or
// whose order cost less than their deposit, gets the deposit back), so
// only the sum is checked.
function checkBill(bill) {
  const shares = Object.values(bill?.shares ?? {});
  const sum = shares.reduce((total, s) => total + (s.toPay ?? 0), 0);
  if (shares.length === 0 || sum !== bill.leftToPay) {
    throw new HttpError(409, 'BAD_BILL', "The closed bill doesn't add up. Ask the organizer.");
  }
}

// The one atomic multi-path update (paths from the database root) that
// records a payment: the share or deposit is marked paid, the points
// history gets its entries and the balance changes with
// ServerValue.increment. `at` is an ISO string. A member pays a share or a
// deposit only once per outing, so the history keys come from the outing.
export function buildUpdate(outingId, outing, uid, kind, payment) {
  const { pointsUsed, pointsEarned, at } = payment;
  const update = {};
  if (kind === 'share') {
    update[`outings/${outingId}/paymentStatuses/${uid}`] = 'paidOnline';
  } else {
    update[`outings/${outingId}/depositsPaid/${uid}`] = true;
  }
  if (pointsEarned > 0) {
    update[`pointsHistory/${uid}/${outingId}_${kind}`] = {
      points: pointsEarned,
      label: outing.name,
      outingId,
      at,
    };
  }
  if (pointsUsed > 0) {
    update[`pointsHistory/${uid}/${outingId}_${kind}_discount`] = {
      points: -pointsUsed,
      label: `${outing.name} discount`,
      outingId,
      at,
    };
  }
  update[`loyalty/${uid}/points`] = ServerValue.increment(pointsEarned - pointsUsed);
  return update;
}

// Where the outing moves after this payment, as { from, to }, or null.
// Deposits are only open after the venue accepted the booking, so the last
// deposit books the outing.
export function nextStatus(outing, kind) {
  if (kind === 'deposit' && outing.status === 'deposits' && allDepositsPaid(outing)) {
    return { from: 'deposits', to: 'confirmed' };
  }
  if (kind === 'share' && outing.status === 'billClosed' && allSettled(outing)) {
    return { from: 'billClosed', to: 'settled' };
  }
  return null;
}
