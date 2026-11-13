// POST /api/notify: tell the right people that something happened in an outing.
// Request: { "event": "bookingAccepted", "outingId": "-Nx1", "to": ["uidSara"] }
//          ("to" only for invited and cashConfirmed)
// 200:     { "ok": true, "recipients": 3, "pushed": 2 }
// The server checks the caller and works out the recipients from the live outing
// (lib/notify.js). Without the Firebase env vars: 503 NOT_SET_UP.
// A booking request for a time the venue is closed is turned down at once
// (lib/hours.js) and the people going hear "Booking not accepted" instead.
import { handle } from '../lib/http.js';
import { db, messaging, requireUser } from '../lib/firebaseAdmin.js';
import { readRequest, notifyEvent } from '../lib/notify.js';
import { rejectIfClosed } from '../lib/hours.js';

export default handle(async (req, body) => {
  const request = readRequest(body);
  const uid = await requireUser(req);
  if (request.event === 'bookingRequested' && (await rejectIfClosed(db(), request.outingId, uid))) {
    // Sent by the server, so the caller (often the organizer) hears it too.
    const rejected = { event: 'bookingRejected', outingId: request.outingId };
    return notifyEvent(db(), messaging(), null, rejected, { internal: true });
  }
  return notifyEvent(db(), messaging(), uid, request);
});
