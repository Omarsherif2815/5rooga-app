// Notifications (phase 5): who may send each event, who gets it, and the text.
// The server always works out the recipients itself from the live outing;
// the only list it takes from the app is `to` (invited, cashConfirmed), and
// only when everyone in it belongs to the outing.
import { HttpError } from './http.js';
import { goingIds } from './outingFlow.js';

// Ids become database keys, so only safe characters (push ids use - and _).
const SAFE_ID = /^[A-Za-z0-9_-]{1,64}$/;

// Who may send an event. `c` is the context: { uid, manager, to, internal }.
const isOrganizer = (o, c) => c.uid === o.organizerId;
const isGoing = (o, c) => goingIds(o).includes(c.uid);
// Anyone in the outing, also an invitee whose "no" was the last step missing.
const isMember = (o, c) => Boolean(o.members?.[c.uid]);
// Every venue has a manager (the admin links them), so the venue side is the manager.
const isManager = (o, c) => Boolean(c.manager) && c.uid === c.manager;

const venueName = (o) => o.venue?.name ?? 'The venue';
const personName = (o, id) => o.members?.[id]?.name ?? 'Someone';
const status = (s) => (o) => o.status === s;

// The 9 events (architecture §7.4). One entry per row of the table:
// who may send it, the state the outing must be in, who gets it, and the text.
export const EVENTS = {
  invited: {
    who: isOrganizer,
    ready: (o, c) => c.to.every((id) => o.members?.[id]),
    to: (o, c) => c.to,
    route: '/outing',
    title: "You're invited",
    body: (o) => `${personName(o, o.organizerId)} invited you to ${o.name}.`,
  },
  placeChosen: {
    who: isOrganizer,
    ready: (o) => Boolean(o.venueId ?? o.venue?.id),
    to: (o) => goingIds(o),
    route: '/outing',
    title: 'Place chosen',
    body: (o) => `${o.name} is at ${venueName(o)}.`,
  },
  bookingRequested: {
    who: isMember,
    ready: status('pendingVenue'),
    to: (o, c) => [c.manager],
    route: '/manage/booking',
    title: 'New booking request',
    body: (o) => `${o.name}: ${goingIds(o).length} people want to book.`,
  },
  bookingAccepted: {
    who: isManager,
    ready: status('confirmed'),
    to: (o) => goingIds(o),
    route: '/outing',
    title: 'Booking accepted',
    body: (o) => `${venueName(o)} accepted ${o.name}.`,
  },
  bookingRejected: {
    who: isManager,
    ready: status('rejected'),
    to: (o) => goingIds(o),
    route: '/outing',
    title: 'Booking not accepted',
    body: (o) => `${venueName(o)} can't take ${o.name}: ${o.rejectReason ?? 'no reason given'}.`,
  },
  billClosed: {
    who: isOrganizer,
    ready: status('billClosed'),
    to: (o) =>
      Object.entries(o.closedBill?.shares ?? {})
        .filter(([, share]) => (share.toPay ?? 0) > 0)
        .map(([id]) => id),
    route: '/bill',
    title: 'The bill is ready',
    body: (o) => `Open ${o.name} to see and pay your share.`,
  },
  cashPending: {
    who: isGoing,
    ready: (o, c) => o.paymentStatuses?.[c.uid] === 'cashPending',
    // The manager confirms the cash.
    to: (o, c) => [c.manager],
    route: '/manage/booking',
    title: 'Cash payment to confirm',
    body: (o, c) => `${personName(o, c.uid)} will pay cash for ${o.name}.`,
    // Several people can pay cash, so each gets their own inbox entry.
    subject: (c) => c.uid,
  },
  cashConfirmed: {
    who: isManager,
    ready: (o, c) => c.to.every((id) => o.paymentStatuses?.[id] === 'paidCash'),
    to: (o, c) => c.to,
    route: '/bill',
    title: 'Cash payment confirmed',
    body: (o) => `${venueName(o)} confirmed your cash payment for ${o.name}.`,
  },
  settled: {
    who: isManager,
    ready: status('settled'),
    to: (o) => [o.organizerId],
    route: '/bill',
    title: 'Bill settled',
    body: (o) => `Everyone has paid for ${o.name}.`,
  },
};

// Checks the request body. Returns { event, outingId, to }, or throws 400.
export function readRequest(body) {
  const { event, outingId, to } = body;
  const needsTo = event === 'invited' || event === 'cashConfirmed';
  const toOk =
    !needsTo ||
    (Array.isArray(to) && to.length > 0 && to.length <= 50 && to.every((id) => SAFE_ID.test(id)));
  if (!Object.hasOwn(EVENTS, event ?? '') || !SAFE_ID.test(outingId ?? '') || !toOk) {
    throw new HttpError(400, 'BAD_INPUT', 'Send a known event, an outingId, and "to" for invited or cashConfirmed.');
  }
  return { event, outingId, to: needsTo ? to : [] };
}

// Throws 403 if the caller may not send this event, 409 if the outing isn't
// in the right state. An internal call (payments/online.js) skips the caller check.
export function canTrigger(event, outing, c) {
  const e = EVENTS[event];
  if (!c.internal && !e.who(outing, c)) {
    throw new HttpError(403, 'NOT_ALLOWED', "You can't send this update.");
  }
  if (!e.ready(outing, c)) {
    throw new HttpError(409, 'WRONG_STATE', "This doesn't match the outing right now.");
  }
}

// Who gets it: no duplicates, no empty ids, and never the caller.
export function recipients(event, outing, c) {
  const ids = EVENTS[event].to(outing, c).filter((id) => id && id !== c.uid);
  return [...new Set(ids)];
}

// The inbox entry and push text (without `at`).
export function message(event, outing, outingId, c) {
  const e = EVENTS[event];
  return { event, title: e.title, body: e.body(outing, c), route: e.route, outingId };
}

// Deterministic inbox id, so a retry overwrites instead of adding a copy.
export function inboxId(event, outingId, c) {
  const subject = EVENTS[event].subject?.(c);
  return subject ? `${event}_${outingId}_${subject}` : `${event}_${outingId}`;
}

// Tokens FCM says are gone for good (the app was uninstalled, or the token is bad).
export function deadTokens(tokens, responses) {
  const gone = ['messaging/registration-token-not-registered', 'messaging/invalid-argument'];
  return tokens.filter((t, i) => !responses[i].success && gone.includes(responses[i].error?.code));
}

// Sends one event: checks it, writes every recipient's inbox in one update,
// then pushes to their phones. `database` is the admin database and `push`
// the admin messaging (fakes in tests; without `push` only the inbox is written).
// `uid` is the caller; `internal` is true for calls from payments/online.js.
export async function notifyEvent(database, push, uid, request, { internal = false, now = new Date() } = {}) {
  const { event, outingId, to = [] } = request;
  const outing = (await database.ref(`outings/${outingId}`).get()).val();
  if (!outing) throw new HttpError(404, 'NOT_FOUND', "This outing doesn't exist.");
  const venueId = outing.venueId ?? outing.venue?.id;
  const manager = venueId ? (await database.ref(`venueManagers/${venueId}`).get()).val() : null;
  const c = { uid, manager, to, internal };

  canTrigger(event, outing, c);
  const people = recipients(event, outing, c);
  const entry = { ...message(event, outing, outingId, c), at: now.toISOString() };
  const id = inboxId(event, outingId, c);

  const pushed = await deliver(database, push, people, id, entry);
  return { ok: true, recipients: people.length, pushed };
}

// Writes `entry` into every person's inbox under `id` (one update), then
// pushes it to their phones. Returns how many phones got it. Also used for
// friend requests (lib/friends.js).
export async function deliver(database, push, people, id, entry) {
  if (people.length > 0) {
    const update = {};
    for (const person of people) update[`notifications/${person}/${id}`] = entry;
    await database.ref().update(update);
  }
  let pushed = 0;
  if (push) {
    for (const person of people) pushed += await pushTo(database, push, person, entry);
  }
  return pushed;
}

// Pushes to every phone of one person and removes dead tokens.
// Returns how many phones got it.
async function pushTo(database, push, uid, entry) {
  const tokensRef = database.ref(`users/${uid}/fcmTokens`);
  const tokens = Object.keys((await tokensRef.get()).val() ?? {});
  if (tokens.length === 0) return 0;
  const result = await push.sendEachForMulticast({
    tokens,
    notification: { title: entry.title, body: entry.body },
    data: { route: entry.route, outingId: entry.outingId ?? '', event: entry.event },
    android: { priority: 'high' },
  });
  const dead = deadTokens(tokens, result.responses);
  if (dead.length > 0) {
    await tokensRef.update(Object.fromEntries(dead.map((t) => [t, null])));
  }
  return result.successCount;
}
