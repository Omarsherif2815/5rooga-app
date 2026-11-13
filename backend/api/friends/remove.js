// POST /api/friends/remove: end a friendship on both sides, or block someone.
// Request: { "uid": "uidSara", "block": false }   200: { "ok": true }
// Removes users/{caller}/friends/{uid} and users/{uid}/friends/{caller};
// with "block": true it also writes users/{caller}/blocked/{uid} and drops
// any friend request between them, see lib/friends.js.
import { handle } from '../../lib/http.js';
import { db, requireUser } from '../../lib/firebaseAdmin.js';
import { readUid, removeFriend } from '../../lib/friends.js';

export default handle(async (req, body) => {
  const otherUid = readUid(body, 'uid');
  const uid = await requireUser(req);
  return removeFriend(db(), uid, otherUid, body.block === true);
});
