// POST /api/payments/paymob/start: start a card payment with Paymob (TEST MODE).
// Checks the payment exactly like /api/payments/online, creates a Paymob
// intention and answers the checkout page to open. Nothing is marked paid
// here: the webhook does that when Paymob says the card payment succeeded.
// What was started is saved in paymobOrders/{Paymob order id} (outing, uid,
// kind, points used), so the webhook trusts only the signed order id.
//
// Paymob's callback and redirect go to the backend's production address
// (VERCEL_PROJECT_PRODUCTION_URL, set by Vercel), never to the request's Host.
//
// Request: { outingId, kind: "share" | "deposit", amount, pointsUsed }
// 200:     { checkoutUrl }
import { handle, HttpError } from '../../../lib/http.js';
import { db, requireUser } from '../../../lib/firebaseAdmin.js';
import { readRequest, checkPayment } from '../../../lib/payments.js';
import {
  paymobConfig,
  makeReference,
  buildIntention,
  billingFor,
  paymobReason,
  checkoutUrl,
  INTENTION_URL,
} from '../../../lib/paymob.js';

export default handle(async (req, body) => {
  const uid = await requireUser(req);
  const config = paymobConfig();
  const host = process.env.VERCEL_PROJECT_PRODUCTION_URL;
  if (!host) {
    throw new HttpError(503, 'PAYMOB_NOT_SET_UP', "Card payments aren't set up on the server yet.");
  }
  const backendUrl = `https://${host}`;
  return startPaymob(db(), uid, body, { config, backendUrl });
});

// `database` is the admin database and `fetchFn` calls Paymob (fakes in tests).
export async function startPaymob(database, uid, body, options) {
  const { config, backendUrl, fetchFn = fetch, now = new Date() } = options;
  const request = readRequest(body);
  const { outingId, kind } = request;

  // Same checks as an online payment: member, right status, not paid, amount.
  const outing = (await database.ref(`outings/${outingId}`).get()).val();
  if (!outing) throw new HttpError(404, 'NOT_FOUND', "This outing doesn't exist.");
  const balance = (await database.ref(`loyalty/${uid}/points`).get()).val() ?? 0;
  const amount = checkPayment(outing, uid, request, balance);
  // Sent by InstaPay (change #29): the venue confirms it, so no card too.
  // Only checked here: a card page opened before still counts when Paymob
  // says it was paid (the webhook then clears the InstaPay one).
  if (kind === 'deposit' && outing.depositsPending?.[uid]) {
    throw new HttpError(409, 'ALREADY_PAID', 'You sent your deposit by InstaPay. The venue will confirm it.');
  }

  // Paymob refuses placeholder billing data, so send the payer's real
  // email, mobile and name from users/{uid}.
  const user = (await database.ref(`users/${uid}`).get()).val() ?? {};
  const billing = billingFor(user, outing.members?.[uid]?.name);
  const reference = makeReference(outingId, uid, kind, now.getTime());
  const intention = buildIntention({
    amountPiastres: amount,
    reference,
    integrationId: config.integrationId,
    notificationUrl: `${backendUrl}/api/payments/paymob/webhook`,
    redirectionUrl: `${backendUrl}/api/payments/paymob/done`,
    billing,
  });

  const response = await fetchFn(INTENTION_URL, {
    method: 'POST',
    headers: {
      Authorization: `Token ${config.secretKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(intention),
  });
  const data = await response.json().catch(() => ({}));
  if (!response.ok || !data.client_secret || !data.intention_order_id) {
    console.error('Paymob intention failed', response.status, data);
    // Paymob's own status and short reason, so the app can show why.
    const reason = paymobReason(data);
    const why = reason ? `Paymob ${response.status}: ${reason}` : `Paymob ${response.status}`;
    throw new HttpError(502, 'PAYMOB_FAILED', `Couldn't start the card payment (${why}).`);
  }
  // The webhook finds this by the order id Paymob signs.
  await database.ref(`paymobOrders/${data.intention_order_id}`).set({
    reference,
    outingId,
    uid,
    kind,
    amount,
    pointsUsed: request.pointsUsed,
    at: now.toISOString(),
  });
  return { checkoutUrl: checkoutUrl(config.publicKey, data.client_secret) };
}
