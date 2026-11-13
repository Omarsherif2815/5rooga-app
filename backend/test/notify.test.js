import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  EVENTS,
  readRequest,
  canTrigger,
  recipients,
  message,
  inboxId,
  deadTokens,
  notifyEvent,
} from '../lib/notify.js';
import handler from '../api/notify.js';
import { payOnline } from '../api/payments/online.js';
import { fakeDb } from './fakeDb.js';

// You (organizer), Sara, Omar and Ali are going; Mariam was invited and hasn't answered.
// The venue's manager is "m1".
function outing(extra = {}) {
  return {
    name: 'Friday dinner',
    organizerId: 'you',
    status: 'vote',
    venueId: 'cafe-nile',
    venue: { id: 'cafe-nile', name: 'Café Nile', deposit: 20000 },
    members: {
      you: { name: 'Youssef', position: 0 },
      sara: { name: 'Sara', position: 1 },
      omar: { name: 'Omar', position: 2 },
      ali: { name: 'Ali', position: 3 },
      mariam: { name: 'Mariam', position: 4 },
    },
    joined: { sara: true, omar: true, ali: true },
    ...extra,
  };
}

const going = ['you', 'sara', 'omar', 'ali'];
const closedBill = {
  leftToPay: 233300,
  shares: {
    you: { toPay: 78000 },
    sara: { toPay: 64500 },
    omar: { toPay: 0, isException: true },
    ali: { toPay: 90800 },
  },
};

// The 9 events: the outing, a caller who may send it, one who may not,
// who gets it (from the allowed caller), and an outing in the wrong state.
const table = [
  { event: 'invited', o: {}, to: ['mariam'], ok: 'you', no: 'sara', gets: ['mariam'], wrong: { to: ['stranger'] } },
  { event: 'placeChosen', o: { status: 'order' }, ok: 'you', no: 'sara', gets: ['sara', 'omar', 'ali'], wrong: { o: { venueId: undefined, venue: undefined } } },
  { event: 'bookingRequested', o: { status: 'pendingVenue' }, ok: 'sara', no: 'stranger', gets: ['m1'], wrong: { o: { status: 'deposits' } } },
  { event: 'bookingAccepted', o: { status: 'confirmed' }, ok: 'm1', no: 'you', gets: going, wrong: { o: { status: 'pendingVenue' } } },
  { event: 'bookingRejected', o: { status: 'rejected', rejectReason: 'Full that night' }, ok: 'm1', no: 'you', gets: going, wrong: { o: { status: 'confirmed' } } },
  { event: 'billClosed', o: { status: 'billClosed', closedBill }, ok: 'you', no: 'm1', gets: ['sara', 'ali'], wrong: { o: { status: 'confirmed' } } },
  { event: 'cashPending', o: { status: 'billClosed', paymentStatuses: { sara: 'cashPending' } }, ok: 'sara', no: 'mariam', gets: ['m1'], wrong: { o: { paymentStatuses: {} } } },
  { event: 'cashConfirmed', o: { status: 'billClosed', paymentStatuses: { sara: 'paidCash' } }, to: ['sara'], ok: 'm1', no: 'you', gets: ['sara'], wrong: { o: { paymentStatuses: { sara: 'cashPending' } } } },
  { event: 'settled', o: { status: 'settled' }, ok: 'm1', no: 'sara', gets: ['you'], wrong: { o: { status: 'billClosed' } } },
];

const ctx = (uid, to = [], manager = 'm1') => ({ uid, manager, to, internal: false });

// Runs `fn` and checks the HttpError code (and status) it throws.
function throwsCode(fn, status, code) {
  assert.throws(fn, (e) => e.status === status && e.code === code);
}

test('the table covers all 9 events', () => {
  assert.deepEqual(table.map((row) => row.event), Object.keys(EVENTS));
});

for (const row of table) {
  test(`${row.event}: who may send it, who gets it, and the state check`, () => {
    const o = outing(row.o);
    canTrigger(row.event, o, ctx(row.ok, row.to));
    throwsCode(() => canTrigger(row.event, o, ctx(row.no, row.to)), 403, 'NOT_ALLOWED');
    assert.deepEqual(recipients(row.event, o, ctx(row.ok, row.to)), row.gets);

    const wrong = outing({ ...row.o, ...row.wrong.o });
    throwsCode(() => canTrigger(row.event, wrong, ctx(row.ok, row.wrong.to ?? row.to)), 409, 'WRONG_STATE');
  });
}

test('without a manager the organizer acts as the venue', () => {
  canTrigger('bookingAccepted', outing({ status: 'confirmed' }), ctx('you', [], null));
  canTrigger('settled', outing({ status: 'settled' }), ctx('you', [], null));
  // Only a real manager can reject a booking.
  throwsCode(() => canTrigger('bookingRejected', outing({ status: 'rejected' }), ctx('you', [], null)), 403, 'NOT_ALLOWED');
  // Cash to confirm goes to the organizer.
  const cash = outing({ status: 'billClosed', paymentStatuses: { sara: 'cashPending' } });
  assert.deepEqual(recipients('cashPending', cash, ctx('sara', [], null)), ['you']);
});

test('an invitee whose "no" moved the outing on may ask the venue', () => {
  // Mariam declined and was the last one the order step waited for.
  const o = outing({ status: 'pendingVenue', declined: { mariam: true } });
  canTrigger('bookingRequested', o, ctx('mariam'));
  assert.deepEqual(recipients('bookingRequested', o, ctx('mariam')), ['m1']);
});

test('an internal call (payments) skips the caller check but not the state', () => {
  canTrigger('settled', outing({ status: 'settled' }), { uid: 'sara', manager: 'm1', to: [], internal: true });
  throwsCode(
    () => canTrigger('settled', outing({ status: 'billClosed' }), { uid: 'sara', manager: 'm1', to: [], internal: true }),
    409,
    'WRONG_STATE',
  );
});

test('the caller never gets their own notification', () => {
  // The manager accepts; with no manager the organizer accepts and is left out.
  assert.deepEqual(recipients('bookingAccepted', outing({ status: 'confirmed' }), ctx('you', [], null)), ['sara', 'omar', 'ali']);
});

test('bad request body gets 400', () => {
  throwsCode(() => readRequest({ event: 'party', outingId: 'o1' }), 400, 'BAD_INPUT');
  throwsCode(() => readRequest({ event: 'placeChosen', outingId: 'a/b' }), 400, 'BAD_INPUT');
  throwsCode(() => readRequest({ event: 'invited', outingId: 'o1' }), 400, 'BAD_INPUT');
  throwsCode(() => readRequest({ event: 'cashConfirmed', outingId: 'o1', to: ['a.b'] }), 400, 'BAD_INPUT');
  throwsCode(() => readRequest({ event: 'toString', outingId: 'o1' }), 400, 'BAD_INPUT');
  // "to" is ignored for events that don't use it.
  assert.deepEqual(readRequest({ event: 'settled', outingId: 'o1', to: ['x'] }), { event: 'settled', outingId: 'o1', to: [] });
});

test('inbox ids are deterministic; cash pending is one per payer', () => {
  assert.equal(inboxId('bookingAccepted', '-Nx1', ctx('m1')), 'bookingAccepted_-Nx1');
  assert.equal(inboxId('cashPending', '-Nx1', ctx('sara')), 'cashPending_-Nx1_sara');
  assert.equal(inboxId('cashPending', '-Nx1', ctx('ali')), 'cashPending_-Nx1_ali');
});

test('message text and route', () => {
  const o = outing({ status: 'rejected', rejectReason: 'Full that night' });
  assert.deepEqual(message('bookingRejected', o, '-Nx1', ctx('m1')), {
    event: 'bookingRejected',
    title: 'Booking not accepted',
    body: "Café Nile can't take Friday dinner: Full that night.",
    route: '/outing',
    outingId: '-Nx1',
  });
  assert.equal(message('invited', o, '-Nx1', ctx('you')).body, 'Youssef invited you to Friday dinner.');
  assert.equal(message('cashPending', o, '-Nx1', ctx('sara')).route, '/manage/booking');
});

test('dead tokens are the unregistered and invalid ones only', () => {
  const responses = [
    { success: true },
    { success: false, error: { code: 'messaging/registration-token-not-registered' } },
    { success: false, error: { code: 'messaging/internal-error' } },
    { success: false, error: { code: 'messaging/invalid-argument' } },
  ];
  assert.deepEqual(deadTokens(['a', 'b', 'c', 'd'], responses), ['b', 'd']);
});


// A stand-in for FCM: records what was sent; the token "old" is unregistered.
function fakePush() {
  const sent = [];
  return {
    sent,
    sendEachForMulticast: async (msg) => {
      sent.push(msg);
      const responses = msg.tokens.map((t) =>
        t === 'old'
          ? { success: false, error: { code: 'messaging/registration-token-not-registered' } }
          : { success: true },
      );
      return { responses, successCount: responses.filter((r) => r.success).length };
    },
  };
}

test('booking accepted end to end: inbox, push and dead-token cleanup', async () => {
  const database = fakeDb({
    outings: { o1: outing({ status: 'confirmed' }) },
    venueManagers: { 'cafe-nile': 'm1' },
    users: { you: { fcmTokens: { phone1: true, old: true } }, sara: { fcmTokens: { phone2: true } } },
  });
  const push = fakePush();
  const now = new Date('2026-12-06T10:00:00.000Z');
  const request = { event: 'bookingAccepted', outingId: 'o1' };

  const result = await notifyEvent(database, push, 'm1', request, { now });
  assert.deepEqual(result, { ok: true, recipients: 4, pushed: 2 });
  assert.deepEqual(database.root.notifications.you.bookingAccepted_o1, {
    event: 'bookingAccepted',
    title: 'Booking accepted',
    body: 'Café Nile accepted Friday dinner.',
    route: '/outing',
    outingId: 'o1',
    at: '2026-12-06T10:00:00.000Z',
  });
  assert.deepEqual(push.sent[0].data, { route: '/outing', outingId: 'o1', event: 'bookingAccepted' });
  assert.deepEqual(database.root.users.you.fcmTokens, { phone1: true }); // "old" removed

  // A retry overwrites the same inbox entry instead of adding a copy.
  await notifyEvent(database, push, 'm1', request, { now });
  assert.equal(Object.keys(database.root.notifications.you).length, 1);
});

test('a stranger or a missing outing is refused', async () => {
  const database = fakeDb({ outings: { o1: outing({ status: 'confirmed' }) } });
  await assert.rejects(notifyEvent(database, null, 'sara', { event: 'bookingAccepted', outingId: 'o1' }), {
    code: 'NOT_ALLOWED',
  });
  await assert.rejects(notifyEvent(database, null, 'm1', { event: 'bookingAccepted', outingId: 'nope' }), {
    code: 'NOT_FOUND',
  });
});

test('the last online deposit tells the venue manager (internal bookingRequested)', async () => {
  const database = fakeDb({
    outings: {
      o1: outing({ status: 'deposits', joined: { sara: true, omar: true, ali: true, mariam: true }, depositsPaid: { sara: true, omar: true, ali: true, mariam: true } }),
    },
    venueManagers: { 'cafe-nile': 'm1' },
    users: { m1: { fcmTokens: { tablet: true } } },
  });
  const push = fakePush();
  const body = { outingId: 'o1', kind: 'deposit', amount: 20000, pointsUsed: 0 };
  const result = await payOnline(database, 'you', body, new Date(), push);
  assert.equal(result.outingStatus, 'pendingVenue');
  assert.equal(database.root.notifications.m1.bookingRequested_o1.route, '/manage/booking');
  assert.equal(push.sent.length, 1);
});

test('the last online share tells the organizer it is settled', async () => {
  const database = fakeDb({
    outings: {
      o1: outing({ status: 'billClosed', closedBill, paymentStatuses: { you: 'paidOnline', ali: 'paidCash' } }),
    },
    venueManagers: { 'cafe-nile': 'm1' },
  });
  const body = { outingId: 'o1', kind: 'share', amount: 64500, pointsUsed: 0 };
  const result = await payOnline(database, 'sara', body);
  assert.equal(result.outingStatus, 'settled');
  assert.equal(database.root.notifications.you.settled_o1.title, 'Bill settled');
});

test('without Firebase keys the endpoint answers 503, not a crash', async () => {
  delete process.env.FIREBASE_SERVICE_ACCOUNT;
  const req = {
    method: 'POST',
    headers: { authorization: 'Bearer token' },
    body: { event: 'settled', outingId: 'o1' },
  };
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
  assert.equal(status, 503);
  assert.equal(json.error, 'NOT_SET_UP');
});
