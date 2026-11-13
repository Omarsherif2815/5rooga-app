// POST /api/friends/accept: accept a friend request sent to the caller.
// Request: { "fromUid": "uidSara" }   200: { "ok": true, "pushed": 1 }
// Checks the request exists, then makes the friendship two-way, see lib/friends.js.
import { handle } from '../../lib/http.js';
import { db, messaging, requireUser } from '../../lib/firebaseAdmin.js';
import { readUid, acceptRequest } from '../../lib/friends.js';

export default handle(async (req, body) => {
  const fromUid = readUid(body, 'fromUid');
  const uid = await requireUser(req);
  return acceptRequest(db(), messaging(), uid, fromUid);
});
