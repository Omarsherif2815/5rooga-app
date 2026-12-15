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
  sendTestPush,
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

// The events: the outing, a caller who may send it, one who may not,
// who gets it (from the allowed caller), and an outing in the wrong state.
const table = [
  { event: 'invited', o: {}, to: ['mariam'], ok: 'you', no: 'sara', gets: ['mariam'], wrong: { to: ['stranger'] } },
  { event: 'placeChosen', o: { status: 'order' }, ok: 'you', no: 'sara', gets: ['sara', 'omar', 'ali'], wrong: { o: { venueId: undefined, venue: undefined } } },
  { event: 'bookingRequested', o: { status: 'pendingVenue' }, ok: 'sara', no: 'stranger', gets: ['m1'], wrong: { o: { status: 'deposits' } } },
  { event: 'bookingAccepted', o: { status: 'confirmed' }, ok: 'm1', no: 'you', gets: going, wrong: { o: { status: 'pendingVenue' } } },
  { event: 'bookingRejected', o: { status: 'rejected', rejectReason: 'Full that night' }, ok: 'm1', no: 'you', gets: going, wrong: { o: { status: 'confirmed' } } },
  { event: 'billClosed', o: { status: 'billClosed', closedBill }, ok: 'you', no: 'm1', gets: ['sara', 'ali', 'm1'], wrong: { o: { status: 'confirmed' } } },
  { event: 'cashPending', o: { status: 'billClosed', paymentStatuses: { sara: 'cashPending' } }, ok: 'sara', no: 'mariam', gets: ['m1'], wrong: { o: { paymentStatuses: {} } } },
  { event: 'cashConfirmed', o: { status: 'billClosed', paymentStatuses: { sara: 'paidCash' } }, to: ['sara'], ok: 'm1', no: 'you', gets: ['sara'], wrong: { o: { paymentStatuses: { sara: 'cashPending' } } } },
  { event: 'settled', o: { status: 'settled' }, ok: 'm1', no: 'sara', gets: ['you', 'sara', 'omar', 'ali'], wrong: { o: { status: 'billClosed' } } },
  { event: 'memberDeclined', o: { status: 'pendingVenue', declined: { mariam: true } }, ok: 'mariam', no: 'stranger', gets: ['m1'], wrong: { o: { status: 'order' } } },
  // Sara shares fries with Ali and Omar (Ali already accepted) and a mezze with the whole table.
  { event: 'shareRequested', o: { status: 'order', sharedOrders: { sara: { fries: 1, mezze: 1 } }, sharedWith: { sara: { fries: { ali: true, omar: true } } }, shareReplies: { ali: { 'sara~fries': true } } }, ok: 'sara', no: 'mariam', gets: ['omar', 'you', 'ali'], wrong: { o: { sharedOrders: {} } } },
  { event: 'shareAnswered', o: { status: 'order', shareReplies: { ali: { 'sara~fries': false } } }, to: ['sara'], ok: 'ali', no: 'mariam', gets: ['sara'], wrong: { o: { shareReplies: {} } } },
  { event: 'cancelled', o: { status: 'cancelled' }, ok: 'you', no: 'sara', gets: ['sara', 'omar', 'ali', 'm1'], wrong: { o: { status: 'confirmed' } } },
];

const ctx = (uid, to = [], manager = 'm1') => ({ uid, manager, to, internal: false });

// Runs `fn` and checks the HttpError code (and status) it throws.
function throwsCode(fn, status, code) {
  assert.throws(fn, (e) => e.status === status && e.code === code);
}

test('the table covers every event', () => {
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

test('only the manager acts as the venue, never the organizer', () => {
  throwsCode(() => canTrigger('bookingAccepted', outing({ status: 'confirmed' }), ctx('you')), 403, 'NOT_ALLOWED');
  throwsCode(() => canTrigger('settled', outing({ status: 'settled' }), ctx('you')), 403, 'NOT_ALLOWED');
  // Cash to confirm goes to the manager.
  const cash = outing({ status: 'billClosed', paymentStatuses: { sara: 'cashPending' } });
  assert.deepEqual(recipients('cashPending', cash, ctx('sara')), ['m1']);
});

test('the venue manager hears about the bookings at their venue (#24)', () => {
  // InstaPay is confirmed by the venue like cash.
  const insta = outing({ status: 'billClosed', paymentStatuses: { ali: 'instapayPending' } });
  canTrigger('cashPending', insta, ctx('ali'));
  assert.deepEqual(recipients('cashPending', insta, ctx('ali')), ['m1']);
  assert.equal(message('cashPending', insta, 'o1', ctx('ali')).body, 'Ali will pay by InstaPay for Friday dinner.');
  // A deposit sent by InstaPay (#29) too.
  const deposit = outing({ status: 'deposits', depositsPending: { ali: true } });
  canTrigger('cashPending', deposit, ctx('ali'));
  assert.deepEqual(recipients('cashPending', deposit, ctx('ali')), ['m1']);
  assert.equal(message('cashPending', deposit, 'o1', ctx('ali')).body, 'Ali sent the deposit for Friday dinner by InstaPay.');
  throwsCode(() => canTrigger('cashPending', deposit, ctx('sara')), 409, 'WRONG_STATE');
  // The last online share settles the bill: the organizer and the manager hear it.
  const settled = outing({ status: 'settled' });
  // Everyone going and the manager, except Sara whose online payment settled it.
  assert.deepEqual(recipients('settled', settled, { uid: 'sara', manager: 'm1', to: [], internal: true }), [
    'you',
    'omar',
    'ali',
    'm1',
  ]);
  // Only the person who said no can say so.
  throwsCode(() => canTrigger('memberDeclined', outing({ status: 'confirmed' }), ctx('mariam')), 409, 'WRONG_STATE');
});

test("the manager's copy opens the booking, with its own text", async () => {
  const database = fakeDb({
    outings: { o1: outing({ status: 'billClosed', closedBill }) },
    venueManagers: { 'cafe-nile': 'm1' },
  });
  const result = await notifyEvent(database, null, 'you', { event: 'billClosed', outingId: 'o1' });
  assert.equal(result.recipients, 3);
  const inbox = database.root.notifications;
  assert.equal(inbox.sara.billClosed_o1.route, '/bill');
  assert.equal(inbox.m1.billClosed_o1.route, '/manage/booking');
  assert.equal(inbox.m1.billClosed_o1.body, 'The bill for Friday dinner is closed.');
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
  // The organizer chooses the place and is left out of "Place chosen".
  const chosen = recipients('placeChosen', outing({ venueId: 'cafe-nile' }), ctx('you'));
  assert.equal(chosen.includes('you'), false);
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
    { success: false, error: { code: 'messaging/invalid-registration-token' } },
  ];
  assert.deepEqual(deadTokens(['a', 'b', 'c', 'd', 'e'], responses), ['b', 'd', 'e']);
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
  assert.deepEqual(push.sent[0].data, { route: '/outing', outingId: 'o1', event: 'bookingAccepted', id: 'bookingAccepted_o1' });
  assert.deepEqual(database.root.users.you.fcmTokens, { phone1: true }); // "old" removed

  // A retry overwrites the same inbox entry instead of adding a copy.
  await notifyEvent(database, push, 'm1', request, { now });
  assert.equal(Object.keys(database.root.notifications.you).length, 1);
});

test('cashConfirmed covers InstaPay too, with InstaPay wording', () => {
  const instapay = outing({ status: 'billClosed', paymentStatuses: { sara: 'paidInstapay' } });
  const c = { ...ctx('m1'), to: ['sara'] };
  canTrigger('cashConfirmed', instapay, c);
  assert.equal(
    message('cashConfirmed', instapay, 'o1', c).body,
    'Café Nile confirmed your InstaPay payment for Friday dinner.',
  );
  const cash = outing({ status: 'billClosed', paymentStatuses: { sara: 'paidCash' } });
  assert.equal(
    message('cashConfirmed', cash, 'o1', c).body,
    'Café Nile confirmed your cash payment for Friday dinner.',
  );
  throwsCode(
    () => canTrigger('cashConfirmed', outing({ paymentStatuses: { sara: 'instapayPending' } }), c),
    409,
    'WRONG_STATE',
  );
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

test('the last online deposit books the outing and sends nothing', async () => {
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
  // The venue accepted before the deposits, so there is nobody new to tell.
  assert.equal(result.outingStatus, 'confirmed');
  assert.equal(database.root.notifications, undefined);
  assert.equal(push.sent.length, 0);
});

test('bookingAccepted also fits an outing that moved on to the deposits', () => {
  canTrigger('bookingAccepted', outing({ status: 'deposits' }), ctx('m1'));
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
  assert.equal(database.root.notifications.m1.settled_o1.route, '/manage/booking');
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

test("test push goes to the caller's own phones and cleans dead tokens", async () => {
  const database = fakeDb({
    users: { sara: { fcmTokens: { phone: true, old: true } }, ali: { fcmTokens: { other: true } } },
  });
  const push = fakePush();
  const result = await sendTestPush(database, push, 'sara');
  assert.deepEqual(result, { ok: true, tried: 2, succeeded: 1 });
  assert.equal(push.sent.length, 1);
  assert.deepEqual(push.sent[0].tokens, ['phone', 'old']);
  assert.equal(push.sent[0].notification.title, 'Test notification');
  assert.equal(push.sent[0].data.route, '/notifications');
  assert.deepEqual(database.root.users.sara.fcmTokens, { phone: true });
  assert.equal(database.root.notifications, undefined); // no inbox entry
});

test('test push with no saved phone tries nothing', async () => {
  const push = fakePush();
  const result = await sendTestPush(fakeDb({}), push, 'sara');
  assert.deepEqual(result, { ok: true, tried: 0, succeeded: 0 });
  assert.equal(push.sent.length, 0);
});

test('a failing push still keeps the inbox entry', async () => {
  const database = fakeDb({
    outings: { o1: outing({ status: 'confirmed' }) },
    venueManagers: { 'cafe-nile': 'm1' },
    users: { you: { fcmTokens: { phone1: true } } },
  });
  const push = {
    sendEachForMulticast: async () => {
      throw new Error('FCM is down');
    },
  };
  const result = await notifyEvent(database, push, 'm1', { event: 'bookingAccepted', outingId: 'o1' });
  assert.equal(result.pushed, 0);
  assert.equal(database.root.notifications.you.bookingAccepted_o1.title, 'Booking accepted');
});

test('POST /api/notify/test needs a signed-in caller', async () => {
  const { default: testHandler } = await import('../api/notify/test.js');
  let status;
  let json;
  const res = {
    setHeader() {},
    status(s) {
      status = s;
      return this;
    },
    json(j) {
      json = j;
      return this;
    },
  };
  await testHandler({ method: 'POST', headers: {}, body: {} }, res);
  assert.equal(status, 401);
  assert.equal(json.error, 'NO_TOKEN');
});

test('an InstaPay deposit and the later bill payment get separate inbox entries', () => {
  const c = { uid: 'sara', manager: 'm1', to: [] };
  const deposit = { status: 'deposits', depositsPending: { sara: true } };
  const bill = { status: 'billClosed', paymentStatuses: { sara: 'cashPending' } };
  assert.equal(inboxId('cashPending', 'o1', c, deposit), 'cashPending_o1_sara_deposit');
  assert.equal(inboxId('cashPending', 'o1', c, bill), 'cashPending_o1_sara');
});
