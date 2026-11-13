import { test } from 'node:test';
import assert from 'node:assert/strict';
import { isOpenAt, rejectIfClosed, OUTSIDE_HOURS } from '../lib/hours.js';
import { payOnline } from '../api/payments/online.js';
import { fakeDb } from './fakeDb.js';

// 13 Nov 2026 is a Friday, 14 Nov a Saturday, 15 Nov a Sunday.
const fri = (time) => `2026-11-13T${time}:00.000`;
const sat = (time) => `2026-11-14T${time}:00.000`;

test('a normal day: open from opening time, closed at closing time', () => {
  const hours = { fri: { open: '09:00', close: '17:00' } };
  assert.equal(isOpenAt(hours, fri('08:59')), false);
  assert.equal(isOpenAt(hours, fri('09:00')), true);
  assert.equal(isOpenAt(hours, fri('16:59')), true);
  assert.equal(isOpenAt(hours, fri('17:00')), false);
});

test('past midnight: open late and early the next morning', () => {
  const hours = { fri: { open: '18:00', close: '02:00' } };
  assert.equal(isOpenAt(hours, fri('23:30')), true);
  assert.equal(isOpenAt(hours, sat('01:59')), true);
  assert.equal(isOpenAt(hours, sat('02:00')), false);
  assert.equal(isOpenAt(hours, fri('01:00')), false);
});

test('Sunday night hours carry into Monday', () => {
  const hours = { sun: { open: '20:00', close: '03:00' } };
  assert.equal(isOpenAt(hours, '2026-11-16T02:00:00.000'), true);
});

test('a closed day is closed; no hours means always open', () => {
  const hours = { sat: { open: '09:00', close: '17:00' } };
  assert.equal(isOpenAt(hours, fri('12:00')), false);
  assert.equal(isOpenAt(null, fri('04:00')), true);
  assert.equal(isOpenAt({}, fri('04:00')), true);
});

test('a date without a time is not checked (no crash)', () => {
  assert.equal(isOpenAt({ sat: { open: '09:00', close: '17:00' } }, '2026-11-13'), true);
});

// An outing waiting for the venue, on Friday at the given time.
function database(time, status = 'pendingVenue') {
  return fakeDb({
    outings: {
      o1: {
        name: 'Friday dinner',
        organizerId: 'you',
        status,
        date: fri(time),
        venueId: 'cafe-nile',
        venue: { id: 'cafe-nile', name: 'Café Nile', deposit: 20000 },
        members: { you: { name: 'Youssef', position: 0 }, sara: { name: 'Sara', position: 1 } },
        joined: { sara: true },
        depositsPaid: { sara: true },
      },
    },
    venues: { 'cafe-nile': { hours: { fri: { open: '12:00', close: '01:00' } } } },
    venueManagers: { 'cafe-nile': 'manager1' },
  });
}

test('a request inside the hours is left alone', async () => {
  const db = database('20:00');
  assert.equal(await rejectIfClosed(db, 'o1'), false);
  assert.equal(db.root.outings.o1.status, 'pendingVenue');
});

test('a request outside the hours is rejected with the reason', async () => {
  const db = database('10:00');
  assert.equal(await rejectIfClosed(db, 'o1'), true);
  assert.equal(db.root.outings.o1.status, 'rejected');
  assert.equal(db.root.outings.o1.rejectReason, OUTSIDE_HOURS);
});

test('someone outside the outing cannot trigger the rejection', async () => {
  const db = database('10:00');
  assert.equal(await rejectIfClosed(db, 'o1', 'stranger'), false);
  assert.equal(db.root.outings.o1.status, 'pendingVenue');
  assert.equal(await rejectIfClosed(db, 'o1', 'sara'), true);
});

test('only an outing waiting for the venue is rejected', async () => {
  const db = database('10:00', 'confirmed');
  assert.equal(await rejectIfClosed(db, 'o1'), false);
  assert.equal(db.root.outings.o1.status, 'confirmed');
});

test('last deposit outside the hours: rejected, and the organizer is told', async () => {
  const db = database('10:00', 'deposits');
  const body = { outingId: 'o1', kind: 'deposit', amount: 20000, pointsUsed: 0 };
  await payOnline(db, 'you', body);
  assert.equal(db.root.outings.o1.status, 'rejected');
  assert.equal(db.root.notifications.you['bookingRejected_o1'].title, 'Booking not accepted');
  assert.equal(db.root.notifications.manager1, undefined);
});
