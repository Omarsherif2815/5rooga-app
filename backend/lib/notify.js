// Notifications (phase 5): who may send each event, who gets it, and the text.
// The server always works out the recipients itself from the live outing;
// the only list it takes from the app is `to` (invited, cashConfirmed), and
// only when everyone in it belongs to the outing. The venue manager gets
// booking requests, a member saying no, cancellations, payments to confirm,
// the closed bill and the settled bill (#24).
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

// The manager opens every update from Bookings (the booking's page), so
// their copy of an update that also goes to members gets this route.
const MANAGER_ROUTE = '/manage/booking';
// Payments the venue confirms by hand: cash, and InstaPay (#19).
const TO_CONFIRM = ['cashPending', 'instapayPending'];
const CONFIRMED = ['paidCash', 'paidInstapay'];
// The caller sent their deposit by InstaPay and the venue hasn't confirmed it yet.
const sentDeposit = (o, c) => o.status === 'deposits' && Boolean(o.depositsPending?.[c.uid]);
// Who the caller asked to share their shared dishes with and hasn't
// answered yet: the people picked for each dish (sharedWith), or everyone
// going when a dish is for the whole table.
const shareKey = (adder, dishId) => `${adder}~${dishId}`;
function askedToShare(o, adder) {
  const going = goingIds(o);
  const asked = new Set();
  for (const dishId of Object.keys(o.sharedOrders?.[adder] ?? {})) {
    const picked = Object.keys(o.sharedWith?.[adder]?.[dishId] ?? {});
    for (const id of picked.length > 0 ? picked : going) {
      const answered = o.shareReplies?.[id]?.[shareKey(adder, dishId)] !== undefined;
      if (id !== adder && going.includes(id) && !answered) asked.add(id);
    }
  }
  return [...asked];
}
// Steps where people can still order (and so share dishes).
const ORDERING = ['order', 'deposits', 'pendingVenue', 'confirmed'];

// Steps where the venue already has the booking request.
const AT_VENUE = ['pendingVenue', 'rejected', 'deposits', 'confirmed'];

// The events (architecture §7.4, plus the two for sharing a dish). One entry per row of the table:
// who may send it, the state the outing must be in, who gets it, and the text.
// `manager` (optional) is the text the venue manager gets instead of `body`
// when they get an update that members get too.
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
    // Accepted: on to the deposits, or booked when the venue takes none.
    ready: (o) => o.status === 'deposits' || o.status === 'confirmed',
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
    // Everyone with something to pay, and the manager (cash to come).
    to: (o, c) => [
      ...Object.entries(o.closedBill?.shares ?? {})
        .filter(([, share]) => (share.toPay ?? 0) > 0)
        .map(([id]) => id),
      c.manager,
    ],
    route: '/bill',
    title: 'The bill is ready',
    body: (o) => `Open ${o.name} to see and pay your share.`,
    manager: (o) => `The bill for ${o.name} is closed.`,
  },
  cashPending: {
    who: isGoing,
    // A share to pay in cash or by InstaPay, or a deposit sent by InstaPay (#29).
    ready: (o, c) => TO_CONFIRM.includes(o.paymentStatuses?.[c.uid]) || sentDeposit(o, c),
    // The manager confirms the cash (or the InstaPay transfer).
    to: (o, c) => [c.manager],
    route: MANAGER_ROUTE,
    title: 'Payment to confirm',
    body: (o, c) => {
      if (sentDeposit(o, c)) return `${personName(o, c.uid)} sent the deposit for ${o.name} by InstaPay.`;
      const how = o.paymentStatuses?.[c.uid] === 'instapayPending' ? 'by InstaPay' : 'cash';
      return `${personName(o, c.uid)} will pay ${how} for ${o.name}.`;
    },
    // Several people can pay cash, so each gets their own inbox entry; a
    // deposit has its own too, so paying the bill later doesn't replace it.
    subject: (c, o) => (sentDeposit(o, c) ? `${c.uid}_deposit` : c.uid),
  },
  cashConfirmed: {
    who: isManager,
    // The venue confirmed the cash or the InstaPay transfer (#19).
    ready: (o, c) => c.to.every((id) => CONFIRMED.includes(o.paymentStatuses?.[id])),
    to: (o, c) => c.to,
    route: '/bill',
    title: 'Payment confirmed',
    body: (o, c) => {
      const how = o.paymentStatuses?.[c.to[0]] === 'paidInstapay' ? 'InstaPay' : 'cash';
      return `${venueName(o)} confirmed your ${how} payment for ${o.name}.`;
    },
  },
  settled: {
    who: isManager,
    ready: status('settled'),
    // Everyone going, and the manager (the one who confirmed the last
    // payment is left out, like every sender).
    to: (o, c) => [...goingIds(o), c.manager],
    route: '/bill',
    title: 'Bill settled',
    body: (o) => `Everyone has paid for ${o.name}.`,
  },
  // An invitee said no after the booking request went to the venue.
  memberDeclined: {
    who: isMember,
    ready: (o, c) => Boolean(o.declined?.[c.uid]) && AT_VENUE.includes(o.status),
    to: (o, c) => [c.manager],
    route: MANAGER_ROUTE,
    title: "Someone can't come",
    body: (o, c) => `${personName(o, c.uid)} won't come to ${o.name}.`,
    subject: (c) => c.uid,
  },
  // Someone shared dishes with people who have to accept first.
  shareRequested: {
    who: isGoing,
    ready: (o, c) => ORDERING.includes(o.status) && askedToShare(o, c.uid).length > 0,
    to: (o, c) => askedToShare(o, c.uid),
    route: '/outing',
    title: 'Share a dish?',
    body: (o, c) => `${personName(o, c.uid)} wants to share a dish with you in ${o.name}. Open it to accept or decline.`,
    subject: (c) => c.uid,
  },
  // Someone accepted or declined a dish shared with them; `to` is the
  // person who shared it.
  shareAnswered: {
    who: isGoing,
    ready: (o, c) =>
      c.to.every((id) =>
        Object.keys(o.shareReplies?.[c.uid] ?? {}).some((key) => key.startsWith(`${id}~`)),
      ),
    to: (o, c) => c.to,
    route: '/outing',
    title: 'Share answered',
    body: (o, c) => `${personName(o, c.uid)} answered your shared dish in ${o.name}.`,
    subject: (c) => c.uid,
  },
  // The organizer cancelled (the app sends it once the venue had the request).
  cancelled: {
    who: isOrganizer,
    ready: status('cancelled'),
    to: (o, c) => [...goingIds(o), c.manager],
    route: '/outing',
    title: 'Outing cancelled',
    body: (o) => `${personName(o, o.organizerId)} cancelled ${o.name}.`,
  },
};

// Checks the request body. Returns { event, outingId, to }, or throws 400.
export function readRequest(body) {
  const { event, outingId, to } = body;
  const needsTo = event === 'invited' || event === 'cashConfirmed' || event === 'shareAnswered';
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

// The inbox entry and push text (without `at`). The manager's copy opens
// the booking (and has its own text when the event has one).
export function message(event, outing, outingId, c, forManager = false) {
  const e = EVENTS[event];
  if (forManager) {
    const body = (e.manager ?? e.body)(outing, c);
    return { event, title: e.title, body, route: MANAGER_ROUTE, outingId };
  }
  return { event, title: e.title, body: e.body(outing, c), route: e.route, outingId };
}

// Deterministic inbox id, so a retry overwrites instead of adding a copy.
export function inboxId(event, outingId, c, outing = {}) {
  const subject = EVENTS[event].subject?.(c, outing);
  return subject ? `${event}_${outingId}_${subject}` : `${event}_${outingId}`;
}

// Tokens FCM says are gone for good (the app was uninstalled, or the token is bad).
export function deadTokens(tokens, responses) {
  const gone = [
    'messaging/registration-token-not-registered',
    'messaging/invalid-registration-token',
    'messaging/invalid-argument',
  ];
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
  const at = now.toISOString();
  const id = inboxId(event, outingId, c, outing);

  // Members get one entry; the manager (if they are a recipient) their own.
  const members = people.filter((p) => p !== manager);
  let pushed = await deliver(database, push, members, id, { ...message(event, outing, outingId, c), at });
  if (members.length < people.length) {
    const entry = { ...message(event, outing, outingId, c, true), at };
    pushed += await deliver(database, push, [manager], id, entry);
  }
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
    for (const person of people) pushed += (await pushTo(database, push, person, entry, id)).succeeded;
  }
  return pushed;
}

// Pushes to every phone of one person and removes dead tokens.
// Returns { tried, succeeded }: how many phones it was sent to and how many
// got it. A failing push is logged (Vercel logs) and never undoes the inbox
// entry already written.
async function pushTo(database, push, uid, entry, id = '') {
  const tokensRef = database.ref(`users/${uid}/fcmTokens`);
  const tokens = Object.keys((await tokensRef.get()).val() ?? {});
  if (tokens.length === 0) {
    console.log(`push ${entry.event}: ${uid} has no saved phone`);
    return { tried: 0, succeeded: 0 };
  }
  try {
    const result = await push.sendEachForMulticast({
      tokens,
      notification: { title: entry.title, body: entry.body },
      data: { route: entry.route, outingId: entry.outingId ?? '', event: entry.event, id },
      android: { priority: 'high' },
    });
    const dead = deadTokens(tokens, result.responses);
    if (dead.length > 0) {
      await tokensRef.update(Object.fromEntries(dead.map((t) => [t, null])));
    }
    const failed = result.responses.filter((r) => !r.success).map((r) => r.error?.code);
    if (failed.length > 0) console.log(`push ${entry.event}: ${uid} failed`, failed);
    return { tried: tokens.length, succeeded: result.successCount };
  } catch (e) {
    console.error(`push ${entry.event} to ${uid} failed`, e);
    return { tried: tokens.length, succeeded: 0 };
  }
}

// POST /api/notify/test (#21): pushes "Test notification" to the caller's
// own phones only, so push can be checked end to end without an outing.
// Writes nothing in the inbox. Returns { ok, tried, succeeded }.
export async function sendTestPush(database, push, uid) {
  const entry = {
    event: 'test',
    title: 'Test notification',
    body: 'Push notifications work on this phone.',
    route: '/notifications',
  };
  const { tried, succeeded } = await pushTo(database, push, uid, entry);
  return { ok: true, tried, succeeded };
}
