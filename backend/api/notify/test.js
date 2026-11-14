// POST /api/notify/test: push "Test notification" to the caller's own phones
// (every token at users/{caller}/fcmTokens), to check push end to end.
// Only for debugging (curl): the app has no button for it since #32.
// Request: {}   200: { "ok": true, "tried": 1, "succeeded": 1 }
// tried 0: this user has no saved phone token. Without the Firebase env
// vars: 503 NOT_SET_UP.
import { handle } from '../../lib/http.js';
import { db, messaging, requireUser } from '../../lib/firebaseAdmin.js';
import { sendTestPush } from '../../lib/notify.js';

export default handle(async (req) => {
  const uid = await requireUser(req);
  return sendTestPush(db(), messaging(), uid);
});
