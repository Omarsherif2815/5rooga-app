// POST /api/ai/venue-suggestions (any signed-in user). Writes nothing.
// Request: { "prompt": "Something active and cheap for 5 near Zamalek", "groupSize": 5,
//            "near": { "lat": 30.06, "lng": 31.22 } }      (groupSize and near are optional)
// 200:     { "suggestions": [{ "venueId": "smash-padel", "reason": "Active, in Zamalek" }] }
// Without the Firebase env vars: 503 NOT_SET_UP; without GEMINI_API_KEY: 503 AI_NOT_SET_UP.
import { handle } from '../../lib/http.js';
import { db, requireUser } from '../../lib/firebaseAdmin.js';
import { askJson } from '../../lib/gemini.js';
import { readRequest, suggestVenues } from '../../lib/venueSuggestions.js';

export default handle(async (req, body) => {
  const request = readRequest(body);
  await requireUser(req);
  const [venues, menus] = await Promise.all([
    db().ref('venues').get(),
    db().ref('menus').get(),
  ]);
  return suggestVenues(venues.val(), menus.val(), request, askJson);
});
