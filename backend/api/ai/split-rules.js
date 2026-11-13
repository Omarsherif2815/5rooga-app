// POST /api/ai/split-rules (organizer only). Writes nothing.
// Request: { "outingId": "-Nx1", "text": "It's Omar's birthday, he doesn't pay" }
// 200:     { "exceptions": [{ "memberId": "uidOmar", "reason": "Birthday" }],
//            "note": "Omar pays 0 (Birthday).", "ignored": [] }
// Without the Firebase env vars: 503 NOT_SET_UP; without GEMINI_API_KEY: 503 AI_NOT_SET_UP.
import { handle } from '../../lib/http.js';
import { db, requireUser } from '../../lib/firebaseAdmin.js';
import { askJson } from '../../lib/gemini.js';
import { readRequest, suggestSplitRules } from '../../lib/splitRules.js';

export default handle(async (req, body) => {
  const { outingId, text } = readRequest(body);
  const uid = await requireUser(req);
  const snap = await db().ref(`outings/${outingId}`).get();
  return suggestSplitRules(snap.val(), uid, text, askJson);
});
