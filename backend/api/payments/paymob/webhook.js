// POST /api/payments/paymob/webhook: Paymob's "transaction processed"
// callback (TEST MODE). Set as the intention's notification_url.
//
// 1. The ?hmac= must match (HMAC-SHA512 with PAYMOB_HMAC_SECRET), else 401.
// 2. Unsuccessful or pending transactions are ignored (200).
// 3. What was paid is read from paymobOrders/{order id} (saved by /start).
//    order.id is signed; merchant_order_id is not, so it isn't trusted.
// 4. Each transaction id is handled once (paymobTransactions/{id}).
// 5. A successful one is recorded with payOnline (marked paid, points,
//    outing moves on), with the points quoted at /start.
// Paymob only needs a quick 200; problems are logged, not returned.
import { db, messaging } from '../../../lib/firebaseAdmin.js';
import { HttpError } from '../../../lib/http.js';
import { paymobConfig, verifyHmac, isPaidTransaction } from '../../../lib/paymob.js';
import { payOnline } from '../online.js';

export default async function handler(req, res) {
  if (req.method !== 'POST') {
    res.setHeader('Allow', 'POST');
    return res.status(405).json({ error: 'METHOD_NOT_ALLOWED', message: 'Use POST.' });
  }
  try {
    const config = paymobConfig();
    const body = typeof req.body === 'string' ? JSON.parse(req.body || '{}') : (req.body ?? {});
    const result = await handlePaymob(db(), body, req.query?.hmac, {
      hmacSecret: config.hmacSecret,
      push: messaging(),
    });
    return res.status(result.status).json(result.json);
  } catch (e) {
    if (e instanceof HttpError) {
      return res.status(e.status).json({ error: e.code, message: e.message });
    }
    console.error(e);
    return res.status(500).json({ error: 'INTERNAL', message: 'Something went wrong.' });
  }
}

// The webhook without HTTP: returns { status, json }. `database` is the
// admin database (a fake in tests).
export async function handlePaymob(database, body, hmac, options) {
  const { hmacSecret, push = null, now = new Date() } = options;
  const obj = body?.obj;
  if (!verifyHmac(obj, hmac, hmacSecret)) {
    return { status: 401, json: { error: 'BAD_HMAC' } };
  }
  if (body.type && body.type !== 'TRANSACTION') {
    return { status: 200, json: { ok: true, ignored: 'not a transaction' } };
  }
  if (!isPaidTransaction(obj)) {
    return { status: 200, json: { ok: true, ignored: 'not paid' } };
  }
  const orderId = obj.order?.id;
  const started = Number.isInteger(orderId)
    ? (await database.ref(`paymobOrders/${orderId}`).get()).val()
    : null;
  if (!started) {
    console.error('Paymob: unknown order', orderId);
    return { status: 200, json: { ok: true, ignored: 'unknown order' } };
  }

  // Claim the transaction id; a second callback for it is a duplicate.
  const seenRef = database.ref(`paymobTransactions/${obj.id}`);
  const claim = await seenRef.transaction((current) =>
    current ? undefined : { at: now.toISOString(), reference: started.reference },
  );
  if (!claim.committed) {
    return { status: 200, json: { ok: true, ignored: 'duplicate' } };
  }

  const { outingId, uid, kind, pointsUsed } = started;
  const amount = obj.amount_cents;

  try {
    const paid = await payOnline(database, uid, { outingId, kind, amount, pointsUsed }, now, push);
    await seenRef.update({ result: 'paid' });
    return { status: 200, json: { ok: true, outingStatus: paid.outingStatus } };
  } catch (e) {
    if (e instanceof HttpError) {
      // The card was charged but the payment can't be recorded (e.g. already
      // paid): keep a note so it can be refunded from the Paymob dashboard.
      console.error('Paymob: payment not recorded', obj.id, e.code);
      await seenRef.update({ result: e.code });
      return { status: 200, json: { ok: true, ignored: e.code } };
    }
    // Unexpected (database down): free the id so Paymob's retry is handled.
    await seenRef.remove();
    throw e;
  }
}
