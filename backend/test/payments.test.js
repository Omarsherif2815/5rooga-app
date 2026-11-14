import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readRequest, checkPayment, buildUpdate, nextStatus } from '../lib/payments.js';
import handler, { payOnline } from '../api/payments/online.js';
import { fakeDb } from './fakeDb.js';

// The reference outing from CLAUDE.md, with the bill closed.
// Shares (piastres): You 780, Sara 645, Omar 0 (birthday), Ali 908 = 2,333 EGP.
function billOuting(extra = {}) {
  return {
    name: 'Friday dinner',
    organizerId: 'you',
    status: 'billClosed',
    venueId: 'cafe-nile',
    venue: { id: 'cafe-nile', name: 'Café Nile', deposit: 20000 },
    members: {
      you: { name: 'Youssef', position: 0 },
      sara: { name: 'Sara', position: 1 },
      omar: { name: 'Omar', position: 2 },
      ali: { name: 'Ali', position: 3 },
    },
    joined: { sara: true, omar: true, ali: true },
    paymentStatuses: { sara: 'cashPending', ali: 'paidOnline' },
    closedBill: {
      leftToPay: 233300,
      shares: {
        you: { toPay: 78000 },
        sara: { toPay: 64500 },
        omar: { toPay: 0, isException: true },
        ali: { toPay: 90800 },
      },
    },
    ...extra,
  };
}

const share = (amount, pointsUsed = 0) => ({ kind: 'share', amount, pointsUsed });
const deposit = (amount, pointsUsed = 0) => ({ kind: 'deposit', amount, pointsUsed });

// Runs `fn` and checks the HttpError code (and status) it throws.
function throwsCode(fn, status, code) {
  assert.throws(fn, (e) => e.status === status && e.code === code);
}

test('reference: 780 EGP share with 200 points expects 760 EGP', () => {
  assert.equal(checkPayment(billOuting(), 'you', share(76000, 200), 240), 76000);
});

test('not a going member gets 403', () => {
  throwsCode(() => checkPayment(billOuting(), 'mariam', share(78000), 0), 403, 'NOT_A_MEMBER');
});

test('wrong status gets 409', () => {
  const o = billOuting({ status: 'confirmed' });
  throwsCode(() => checkPayment(o, 'you', share(78000), 0), 409, 'WRONG_STATE');
  throwsCode(() => checkPayment(billOuting(), 'you', deposit(20000), 0), 409, 'WRONG_STATE');
});

test('amount mismatch gets 422 with the expected amount', () => {
  assert.throws(
    () => checkPayment(billOuting(), 'you', share(77000), 0),
    (e) => e.status === 422 && e.code === 'AMOUNT_MISMATCH' && e.extra.expectedAmount === 78000,
  );
});

test('points must be a multiple of 100', () => {
  throwsCode(() => checkPayment(billOuting(), 'you', share(76000, 150), 240), 400, 'BAD_POINTS');
});

test('too many points: more than the balance or than the share allows', () => {
  throwsCode(
    () => checkPayment(billOuting(), 'you', share(76000, 200), 199),
    409,
    'NOT_ENOUGH_POINTS',
  );
  // Sara's 645 EGP share allows at most 6,400 points, whatever her balance.
  throwsCode(
    () => checkPayment(billOuting({ paymentStatuses: {} }), 'sara', share(0, 6500), 9999),
    409,
    'NOT_ENOUGH_POINTS',
  );
});

test('a deposit can not use points', () => {
  const o = billOuting({ status: 'deposits' });
  throwsCode(() => checkPayment(o, 'you', deposit(10000, 100), 240), 400, 'BAD_POINTS');
  assert.equal(checkPayment(o, 'you', deposit(20000), 240), 20000);
});

test('already paid share or deposit gets 409', () => {
  throwsCode(() => checkPayment(billOuting(), 'ali', share(90800), 0), 409, 'ALREADY_PAID');
  const o = billOuting({ status: 'deposits', depositsPaid: { you: true } });
  throwsCode(() => checkPayment(o, 'you', deposit(20000), 0), 409, 'ALREADY_PAID');
});

test('a card deposit paid after an InstaPay one was sent still counts, and clears it', () => {
  // The card page was already open; Paymob says it was paid (#29). The
  // start endpoint refuses a new card payment instead (paymob.test.js).
  const o = billOuting({ status: 'deposits', depositsPending: { you: true } });
  assert.equal(checkPayment(o, 'you', deposit(20000), 0), 20000);
  const update = buildUpdate('o1', o, 'you', 'deposit', { amount: 20000, pointsUsed: 0, pointsEarned: 20, at: 'now' });
  assert.equal(update['outings/o1/depositsPaid/you'], true);
  assert.equal(update['outings/o1/depositsPending/you'], null);
});

test('a share of 0 (birthday) has nothing to pay', () => {
  throwsCode(() => checkPayment(billOuting(), 'omar', share(0), 0), 409, 'NOTHING_TO_PAY');
});

test('a closed bill that does not add up is refused', () => {
  const o = billOuting();
  o.closedBill.leftToPay = 233400;
  throwsCode(() => checkPayment(o, 'you', share(78000), 0), 409, 'BAD_BILL');
});

test('an exempt member who paid a deposit has a negative share: others can still pay', () => {
  // Everyone paid the 200 EGP deposit; Omar (birthday) gets his back.
  const o = billOuting({
    paymentStatuses: {},
    closedBill: {
      leftToPay: 40000,
      shares: {
        you: { toPay: 30000 },
        sara: { toPay: 30000 },
        omar: { toPay: -20000, isException: true },
      },
    },
  });
  assert.equal(checkPayment(o, 'you', share(30000), 0), 30000);
  throwsCode(() => checkPayment(o, 'omar', share(0), 0), 409, 'NOTHING_TO_PAY');
  // Omar has nothing to pay, so he counts as settled.
  const paid = { ...o, paymentStatuses: { you: 'paidOnline', sara: 'paidCash' } };
  assert.deepEqual(nextStatus(paid, 'share'), { from: 'billClosed', to: 'settled' });
});

test('bad request body gets 400', () => {
  throwsCode(() => readRequest({ outingId: 'o1', kind: 'tip', amount: 1 }), 400, 'BAD_INPUT');
  throwsCode(() => readRequest({ outingId: 'a/b', kind: 'share', amount: 1 }), 400, 'BAD_INPUT');
  throwsCode(() => readRequest({ outingId: 'o1', kind: 'share', amount: 1.5 }), 400, 'BAD_INPUT');
});

test('the exact multi-path update for a share with points', () => {
  const at = '2026-12-01T20:00:00.000Z';
  const payment = { amount: 76000, pointsUsed: 200, pointsEarned: 76, at };
  assert.deepEqual(buildUpdate('-Nx1', billOuting(), 'you', 'share', payment), {
    'outings/-Nx1/paymentStatuses/you': 'paidOnline',
    'pointsHistory/you/-Nx1_share': { points: 76, label: 'Friday dinner', outingId: '-Nx1', at },
    'pointsHistory/you/-Nx1_share_discount': {
      points: -200,
      label: 'Friday dinner discount',
      outingId: '-Nx1',
      at,
    },
    'loyalty/you/points': { '.sv': { increment: -124 } },
  });
});

test('a deposit update marks depositsPaid and has no discount entry', () => {
  const payment = { amount: 20000, pointsUsed: 0, pointsEarned: 20, at: 'x' };
  const update = buildUpdate('-Nx1', billOuting(), 'you', 'deposit', payment);
  assert.equal(update['outings/-Nx1/depositsPaid/you'], true);
  assert.equal(update['outings/-Nx1/paymentStatuses/you'], undefined);
  assert.equal(update['pointsHistory/you/-Nx1_deposit_discount'], undefined);
  assert.equal(update['pointsHistory/you/-Nx1_deposit'].points, 20);
  assert.deepEqual(update['loyalty/you/points'], { '.sv': { increment: 20 } });
});

test('next status: last deposit and last share', () => {
  const deposits = billOuting({
    status: 'deposits',
    depositsPaid: { you: true, sara: true, omar: true, ali: true },
  });
  assert.deepEqual(nextStatus(deposits, 'deposit'), { from: 'deposits', to: 'confirmed' });
  assert.equal(nextStatus(billOuting(), 'share'), null); // You and Sara still owe
  const settled = billOuting({
    paymentStatuses: { you: 'paidOnline', sara: 'paidCash', ali: 'paidOnline' },
  });
  assert.deepEqual(nextStatus(settled, 'share'), { from: 'billClosed', to: 'settled' });
});

test('reference payment end to end: pay 760 EGP, earn 76, balance 116', async () => {
  const database = fakeDb({
    outings: { o1: billOuting({ paymentStatuses: { sara: 'paidCash', ali: 'paidOnline' } }) },
    loyalty: { you: { points: 240 } },
    venueManagers: { 'cafe-nile': 'manager1' },
  });
  const body = { outingId: 'o1', kind: 'share', amount: 76000, pointsUsed: 200 };
  const result = await payOnline(database, 'you', body);
  assert.deepEqual(result, {
    ok: true,
    status: 'paidOnline',
    amount: 76000,
    pointsUsed: 200,
    pointsEarned: 76,
    balance: 116,
    outingStatus: 'settled', // You were the last one to pay
  });
  const outing = database.root.outings.o1;
  assert.equal(outing.paymentStatuses.you, 'paidOnline');
  assert.equal(outing.isLive, false);
  const at = database.root.pointsHistory.you.o1_share.at;
  assert.equal(new Date(at).toISOString(), at); // stored as an ISO string

  // Paying again is refused (the outing is settled now) and changes nothing.
  await assert.rejects(payOnline(database, 'you', body), { status: 409 });
  assert.equal(database.root.loyalty.you.points, 116);
});

test('nothing can be paid while the booking waits or was turned down', () => {
  for (const status of ['vote', 'order', 'pendingVenue', 'rejected']) {
    const o = billOuting({ status, closedBill: undefined });
    throwsCode(() => checkPayment(o, 'you', deposit(20000), 0), 409, 'WRONG_STATE');
    throwsCode(() => checkPayment(o, 'you', share(78000), 0), 409, 'WRONG_STATE');
  }
});

test('last deposit books the outing (confirmed) and earns points', async () => {
  const database = fakeDb({
    outings: {
      o1: billOuting({ status: 'deposits', depositsPaid: { sara: true, omar: true, ali: true } }),
    },
    venueManagers: { 'cafe-nile': 'manager1' },
  });
  const body = { outingId: 'o1', kind: 'deposit', amount: 20000, pointsUsed: 0 };
  const result = await payOnline(database, 'you', body);
  assert.equal(result.outingStatus, 'confirmed');
  assert.equal(result.balance, 20);
  assert.equal(database.root.outings.o1.depositsPaid.you, true);
});

test('the old simulated endpoint is switched off (410 GONE)', async () => {
  const req = { method: 'POST', headers: { authorization: 'Bearer token' }, body: {} };
  let status;
  let json;
  const res = {
    setHeader() {},
    status(code) {
      status = code;
      return this;
    },
    json(value) {
      json = value;
      return this;
    },
  };
  await handler(req, res);
  assert.equal(status, 410);
  assert.equal(json.error, 'GONE');
});

// Change #28: a venue that takes full payment. You (koshari 100 EGP) and
// Sara (pizza 200 EGP): subtotal 300, service 36, VAT 47 = 383 EGP. The
// venue's app froze the shares when it accepted: You 128, Sara 255.
function fullOuting(extra = {}) {
  return {
    name: 'Rooftop lunch',
    organizerId: 'you',
    status: 'deposits',
    venueId: 'sakia',
    venue: {
      id: 'sakia',
      name: 'Sakia Rooftop',
      needsPreorder: true,
      paymentPolicy: 'full',
      deposit: 0,
      menu: { koshari: { price: 10000 }, pizza: { price: 20000 } },
    },
    members: { you: { position: 0 }, sara: { position: 1 } },
    joined: { sara: true },
    orders: { you: { koshari: 1 }, sara: { pizza: 1 } },
    prepay: { you: 12800, sara: 25500 },
    ...extra,
  };
}

test('full payment: each member pays their frozen pre-order share', () => {
  assert.equal(checkPayment(fullOuting(), 'you', deposit(12800), 0), 12800);
  assert.equal(checkPayment(fullOuting(), 'sara', deposit(25500), 0), 25500);
  throwsCode(() => checkPayment(fullOuting(), 'you', deposit(20000), 0), 422, 'AMOUNT_MISMATCH');
});

test('full payment: shares that do not add up to the pre-order are refused', () => {
  const o = fullOuting({ prepay: { you: 10000, sara: 25500 } });
  throwsCode(() => checkPayment(o, 'you', deposit(10000), 0), 409, 'BAD_PREPAY');
});

test('full payment: a member with nothing to pay before gets 409', () => {
  // Sara's birthday: You pays the whole 383 EGP.
  const o = fullOuting({ prepay: { you: 38300, sara: 0 } });
  throwsCode(() => checkPayment(o, 'sara', deposit(0), 0), 409, 'NOTHING_TO_PAY');
  assert.equal(checkPayment(o, 'you', deposit(38300), 0), 38300);
});

test('pay at the venue: nothing can be paid before, even with a deposit amount saved', () => {
  const o = billOuting({
    status: 'deposits',
    venue: { id: 'cafe-nile', deposit: 20000, paymentPolicy: 'none' },
  });
  throwsCode(() => checkPayment(o, 'you', deposit(20000), 0), 409, 'NOTHING_TO_PAY');
});

test('full payment: the last share books the outing; zero shares count as paid', () => {
  const o = fullOuting({ prepay: { you: 38300, sara: 0 }, depositsPaid: { you: true } });
  assert.deepEqual(nextStatus(o, 'deposit'), { from: 'deposits', to: 'confirmed' });
  assert.equal(nextStatus(fullOuting({ depositsPaid: { you: true } }), 'deposit'), null);
});
