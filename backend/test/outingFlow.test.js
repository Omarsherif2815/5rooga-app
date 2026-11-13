import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  goingIds,
  awaitedIds,
  allDepositsPaid,
  allSettled,
  hasManager,
} from '../lib/outingFlow.js';

// You organizes; Sara and Ali joined; Omar declined; Mariam hasn't answered.
function outing(extra = {}) {
  return {
    organizerId: 'you',
    members: {
      you: { name: 'Youssef', position: 0 },
      sara: { name: 'Sara', position: 1 },
      omar: { name: 'Omar', position: 2 },
      ali: { name: 'Ali', position: 3 },
      mariam: { name: 'Mariam', position: 4 },
    },
    joined: { sara: true, ali: true },
    declined: { omar: true },
    ...extra,
  };
}

test('going is the organizer and who joined, minus who declined', () => {
  assert.deepEqual(goingIds(outing()), ['you', 'sara', 'ali']);
});

test('awaited is everyone who has not declined (pending invitees too)', () => {
  assert.deepEqual(awaitedIds(outing()), ['you', 'sara', 'ali', 'mariam']);
});

test('allDepositsPaid is false while an invitee who has not answered has not paid', () => {
  const o = outing({ depositsPaid: { you: true, sara: true, ali: true } });
  assert.equal(allDepositsPaid(o), false);
});

test('allDepositsPaid ignores who declined', () => {
  const o = outing({
    declined: { omar: true, mariam: true },
    depositsPaid: { you: true, sara: true, ali: true },
  });
  assert.equal(allDepositsPaid(o), true);
});

test('allDepositsPaid is false with no members', () => {
  assert.equal(allDepositsPaid({ organizerId: 'you' }), false);
});

// Reference bill: You 780, Sara 645, Omar 0 (birthday), Ali 908.
function billClosed(paymentStatuses) {
  return outing({
    status: 'billClosed',
    paymentStatuses,
    closedBill: {
      leftToPay: 233300,
      shares: {
        you: { toPay: 78000 },
        sara: { toPay: 64500 },
        omar: { toPay: 0, isException: true },
        ali: { toPay: 90800 },
      },
    },
  });
}

test('allSettled skips zero shares and needs everyone else paid', () => {
  assert.equal(allSettled(billClosed({ ali: 'paidOnline', sara: 'paidCash' })), false);
  assert.equal(
    allSettled(billClosed({ ali: 'paidOnline', sara: 'paidCash', you: 'paidOnline' })),
    true,
  );
});

test('cash pending is not settled', () => {
  assert.equal(
    allSettled(billClosed({ ali: 'paidOnline', sara: 'cashPending', you: 'paidOnline' })),
    false,
  );
});

test('allSettled is false before the bill is closed', () => {
  assert.equal(allSettled(outing()), false);
});

test('hasManager reads venueManagers/{venueId}', async () => {
  const fakeDb = {
    ref: (path) => ({
      get: async () => ({ exists: () => path === 'venueManagers/cafe-nile' }),
    }),
  };
  assert.equal(await hasManager(fakeDb, 'cafe-nile'), true);
  assert.equal(await hasManager(fakeDb, 'strike-alley'), false);
  assert.equal(await hasManager(fakeDb, undefined), false);
});
