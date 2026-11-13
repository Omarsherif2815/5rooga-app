// Venue working hours (the same check as lib/logic/hours.dart).
// Stored at venues/{venueId}/hours/{mon..sun} = { open: "18:00", close: "02:00" };
// a missing day is closed, and no hours at all means always open.
// When close is not after open, the venue stays open past midnight.

const DAY_KEYS = ['sun', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat']; // Date.getDay() order

export const OUTSIDE_HOURS = 'Outside working hours';

// "18:30" -> 1110 minutes after midnight.
function minutesOf(hhmm) {
  const [h, m] = hhmm.split(':').map(Number);
  return h * 60 + m;
}

// True when the venue is open at `date`, the outing's date as the app
// stores it ("2026-11-13T20:00:00.000", the phone's local time, no offset).
// Its day and time are read straight from the text, so the server's own
// time zone doesn't matter.
export function isOpenAt(hours, date) {
  if (!hours || Object.keys(hours).length === 0) return true;
  const parts = String(date).match(/^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})/);
  if (!parts) return true; // no time to check against
  const [, y, mo, d, h, mi] = parts.map(Number);
  const weekday = new Date(Date.UTC(y, mo - 1, d)).getUTCDay();
  const now = h * 60 + mi;

  const today = hours[DAY_KEYS[weekday]];
  if (today) {
    const open = minutesOf(today.open);
    const close = minutesOf(today.close);
    if (close <= open ? now >= open : now >= open && now < close) return true;
  }

  const yesterday = hours[DAY_KEYS[(weekday + 6) % 7]];
  return Boolean(
    yesterday &&
      minutesOf(yesterday.close) <= minutesOf(yesterday.open) &&
      now < minutesOf(yesterday.close),
  );
}

// A booking request (status pendingVenue) for a time the venue is closed is
// turned down at once: the outing moves to rejected with the reason
// "Outside working hours". Returns true when it did that.
// `database` is the admin database (from firebaseAdmin.db()). With `uid`
// (a request from the app) only someone in the outing can trigger it.
export async function rejectIfClosed(database, outingId, uid) {
  const outingRef = database.ref(`outings/${outingId}`);
  const outing = (await outingRef.get()).val();
  const venueId = outing?.venueId ?? outing?.venue?.id;
  if (outing?.status !== 'pendingVenue' || !outing.date || !venueId) return false;
  if (uid !== undefined && !outing.members?.[uid]) return false;
  const hours = (await database.ref(`venues/${venueId}/hours`).get()).val();
  if (isOpenAt(hours, outing.date)) return false;

  let moved = false;
  await database.ref(`outings/${outingId}/status`).transaction((current) => {
    moved = current === 'pendingVenue';
    return moved ? 'rejected' : current;
  });
  if (moved) await outingRef.update({ rejectReason: OUTSIDE_HOURS });
  return moved;
}
