// POST /api/notify: tell the right people that something happened in an outing.
// Request: { "event": "bookingAccepted", "outingId": "-Nx1", "to": ["uidSara"] }
//          ("to" only for invited and cashConfirmed)
// 200:     { "ok": true, "recipients": 3, "pushed": 2 }
// The server checks the caller and works out the recipients from the live outing
// (lib/notify.js). Without the Firebase env vars: 503 NOT_SET_UP.
import { handle } from '../lib/http.js';
import { db, messaging, requireUser } from '../lib/firebaseAdmin.js';
import { readRequest, notifyEvent } from '../lib/notify.js';

export default handle(async (req, body) => {
  const request = readRequest(body);
  const uid = await requireUser(req);
  return notifyEvent(db(), messaging(), uid, request);
});
