// POST /api/friends/request: send a friend request.
// Request: { "toUid": "uidSara" }   200: { "ok": true, "pushed": 1 }
// Writes friendRequests/{toUid}/{caller} and tells them (inbox + push), see lib/friends.js.
import { handle } from '../../lib/http.js';
import { db, messaging, requireUser } from '../../lib/firebaseAdmin.js';
import { readUid, sendRequest } from '../../lib/friends.js';

export default handle(async (req, body) => {
  const toUid = readUid(body, 'toUid');
  const uid = await requireUser(req);
  return sendRequest(db(), messaging(), uid, toUid);
});
