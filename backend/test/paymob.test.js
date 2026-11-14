import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import {
  billingFor,
  buildIntention,
  paymobReason,
  PLACEHOLDER_PHONE,
  checkoutUrl,
  hmacString,
  isPaidTransaction,
  makeReference,
  parseReference,
  paymobConfig,
  verifyHmac,
  INTENTION_URL,
} from '../lib/paymob.js';
import { startPaymob } from '../api/payments/paymob/start.js';
import { handlePaymob } from '../api/payments/paymob/webhook.js';
import doneHandler from '../api/payments/paymob/done.js';
import { fakeDb } from './fakeDb.js';

const SECRET = 'test-hmac-secret';
const config = {
  secretKey: 'sk_test',
  publicKey: 'pk_test',
  integrationId: 12345,
  hmacSecret: SECRET,
};

// The reference outing (shares in piastres): You 780, Sara 645, Omar 0, Ali 908.
function data() {
  return {
    outings: {
      o1: {
        name: 'Friday dinner',
        organizerId: 'you',
        status: 'billClosed',
        venue: { id: 'cafe-nile', name: 'Café Nile', deposit: 20000 },
        members: {
          you: { name: 'Youssef', position: 0 },
          sara: { name: 'Sara', position: 1 },
          omar: { name: 'Omar', position: 2 },
          ali: { name: 'Ali', position: 3 },
        },
        joined: { sara: true, omar: true, ali: true },
        paymentStatuses: { sara: 'cashPending', ali: 'paidOnline' },
        closedBill: {
          leftToPay: 233300,
          shares: {
            you: { toPay: 78000 },
            sara: { toPay: 64500 },
            omar: { toPay: 0, isException: true },
            ali: { toPay: 90800 },
          },
        },
      },
    },
    loyalty: { you: { points: 240 } },
    users: {
      you: { name: 'Youssef Hassan', role: 'member', email: 'youssef@example.com', phone: '01012345678' },
    },
    // What /start saved for Paymob order 555 (the signed order.id).
    paymobOrders: {
      555: {
        reference: 'o1:you:share:1',
        outingId: 'o1',
        uid: 'you',
        kind: 'share',
        amount: 76000,
        pointsUsed: 200,
      },
    },
  };
}

// A successful "transaction processed" callback for `reference`.
function transaction(reference, amount, extra = {}) {
  return {
    id: 777,
    amount_cents: amount,
    created_at: '2026-11-13T20:00:00.000000',
    currency: 'EGP',
    error_occured: false,
    has_parent_transaction: false,
    integration_id: 12345,
    is_3d_secure: true,
    is_auth: false,
    is_capture: false,
    is_refunded: false,
    is_standalone_payment: true,
    is_voided: false,
    order: { id: 555, merchant_order_id: reference },
    owner: 99,
    pending: false,
    source_data: { pan: '2346', sub_type: 'MasterCard', type: 'card' },
    success: true,
    ...extra,
  };
}

const sign = (obj) => createHmac('sha512', SECRET).update(hmacString(obj)).digest('hex');

test('HMAC: the right signature passes, a wrong one or changed field fails', () => {
  const obj = transaction('o1:you:share:1', 76000);
  const hmac = sign(obj);
  assert.equal(verifyHmac(obj, hmac, SECRET), true);
  assert.equal(verifyHmac(obj, hmac.toUpperCase(), SECRET), true);
  assert.equal(verifyHmac(obj, hmac, 'other-secret'), false);
  assert.equal(verifyHmac(obj, 'abc', SECRET), false);
  assert.equal(verifyHmac(obj, undefined, SECRET), false);
  assert.equal(verifyHmac({ ...obj, amount_cents: 1 }, hmac, SECRET), false);
});

test('HMAC string follows the documented field order', () => {
  const obj = transaction('o1:you:share:1', 76000);
  assert.equal(
    hmacString(obj),
    '760002026-11-13T20:00:00.000000EGPfalsefalse77712345truefalsefalsefalsetruefalse55599false2346MasterCardcardtrue',
  );
});

test('reference round trip', () => {
  const ref = makeReference('-Nabc_1', 'uid42', 'deposit', 1700000000000);
  assert.equal(ref, '-Nabc_1:uid42:deposit:1700000000000');
  assert.deepEqual(parseReference(ref), {
    outingId: '-Nabc_1',
    uid: 'uid42',
    kind: 'deposit',
    timestamp: 1700000000000,
  });
  assert.equal(parseReference('nope'), null);
  assert.equal(parseReference('a:b:other:1'), null);
  assert.equal(parseReference(undefined), null);
});

test('intention body shape and checkout url', () => {
  const body = buildIntention({
    amountPiastres: 76000,
    reference: 'o1:you:share:1',
    integrationId: 12345,
    notificationUrl: 'https://x/api/payments/paymob/webhook',
    redirectionUrl: 'https://x/api/payments/paymob/done',
    billing: billingFor({ name: 'Youssef', email: 'y@example.com', phone: '01012345678' }),
  });
  assert.equal(body.amount, 76000);
  assert.equal(body.currency, 'EGP');
  assert.deepEqual(body.payment_methods, [12345]);
  assert.deepEqual(body.items, [{ name: '5rooga share', amount: 76000, quantity: 1 }]);
  assert.deepEqual(body.billing_data, {
    first_name: 'Youssef',
    last_name: 'Youssef',
    email: 'y@example.com',
    phone_number: '+201012345678',
  });
  assert.equal(body.special_reference, 'o1:you:share:1');
  assert.equal(body.notification_url, 'https://x/api/payments/paymob/webhook');
  assert.equal(body.redirection_url, 'https://x/api/payments/paymob/done');
  assert.equal(
    checkoutUrl('pk_test', 'cs_1'),
    'https://accept.paymob.com/unifiedcheckout/?publicKey=pk_test&clientSecret=cs_1',
  );
});

test('billing data: real values, never "NA"; placeholders only when missing', () => {
  assert.deepEqual(billingFor({ name: 'Sara Ali Omar', email: 's@example.com', phone: '+201112223334' }), {
    first_name: 'Sara',
    last_name: 'Ali Omar',
    email: 's@example.com',
    phone_number: '+201112223334',
  });
  // The app saves 01xxxxxxxxx; Paymob gets the international +20 format.
  assert.equal(billingFor({ phone: '01012345678' }).phone_number, '+201012345678');
  const empty = billingFor({}, 'Omar');
  assert.equal(empty.first_name, 'Omar');
  assert.equal(empty.last_name, 'Omar');
  assert.equal(empty.phone_number, PLACEHOLDER_PHONE);
  assert.match(empty.email, /^[^@\s]+@[^@\s]+\.[a-z]+$/);
  assert.ok(!Object.values(empty).includes('NA'));
});

test("Paymob's reason comes from detail, or is Paymob's answer as it is", () => {
  assert.equal(paymobReason({ detail: 'Integration ID/Name does not exist' }), 'Integration ID/Name does not exist');
  assert.equal(
    paymobReason({ billing_data: { phone_number: ['This field is required.'] } }),
    '{"billing_data":{"phone_number":["This field is required."]}}',
  );
  assert.equal(paymobReason({}), '');
  assert.equal(paymobReason(null), '');
  assert.equal(paymobReason({ detail: 'x'.repeat(300) }).length, 150);
});

test('missing env vars give 503 PAYMOB_NOT_SET_UP', () => {
  assert.throws(
    () => paymobConfig({ PAYMOB_SECRET_KEY: 'x' }),
    (e) => e.status === 503 && e.code === 'PAYMOB_NOT_SET_UP',
  );
});

test('only finished successful transactions count as paid', () => {
  const obj = transaction('o1:you:share:1', 76000);
  assert.equal(isPaidTransaction(obj), true);
  assert.equal(isPaidTransaction({ ...obj, success: false }), false);
  assert.equal(isPaidTransaction({ ...obj, pending: true }), false);
  assert.equal(isPaidTransaction({ ...obj, is_refunded: true }), false);
});

test('start: checks the payment, calls Paymob and answers the checkout url', async () => {
  const database = fakeDb(data());
  let call;
  const fetchFn = async (url, init) => {
    call = { url, init };
    return {
      ok: true,
      status: 201,
      json: async () => ({ client_secret: 'cs_abc', intention_order_id: 901 }),
    };
  };
  const result = await startPaymob(
    database,
    'you',
    { outingId: 'o1', kind: 'share', amount: 76000, pointsUsed: 200 },
    { config, backendUrl: 'https://api.test', fetchFn, now: new Date(1700000000000) },
  );
  assert.equal(
    result.checkoutUrl,
    'https://accept.paymob.com/unifiedcheckout/?publicKey=pk_test&clientSecret=cs_abc',
  );
  assert.equal(call.url, INTENTION_URL);
  assert.equal(call.init.headers.Authorization, 'Token sk_test');
  const sent = JSON.parse(call.init.body);
  assert.equal(sent.amount, 76000);
  assert.equal(sent.special_reference, 'o1:you:share:1700000000000');
  assert.equal(sent.notification_url, 'https://api.test/api/payments/paymob/webhook');
  assert.equal(sent.redirection_url, 'https://api.test/api/payments/paymob/done');
  assert.equal(sent.currency, 'EGP');
  assert.deepEqual(sent.payment_methods, [config.integrationId]);
  assert.deepEqual(sent.billing_data, {
    first_name: 'Youssef',
    last_name: 'Hassan',
    email: 'youssef@example.com',
    phone_number: '+201012345678',
  });
  // Nothing is paid yet; what was started is saved by Paymob's order id.
  assert.equal(database.root.outings.o1.paymentStatuses.you, undefined);
  const saved = database.root.paymobOrders['901'];
  assert.equal(saved.reference, 'o1:you:share:1700000000000');
  assert.equal(saved.uid, 'you');
  assert.equal(saved.kind, 'share');
  assert.equal(saved.amount, 76000);
  assert.equal(saved.pointsUsed, 200);
});

test('start: a wrong amount is refused before calling Paymob', async () => {
  let called = false;
  await assert.rejects(
    startPaymob(
      fakeDb(data()),
      'you',
      { outingId: 'o1', kind: 'share', amount: 70000, pointsUsed: 0 },
      { config, backendUrl: 'https://api.test', fetchFn: async () => (called = true) },
    ),
    (e) => e.status === 422 && e.code === 'AMOUNT_MISMATCH',
  );
  assert.equal(called, false);
});

test('start: a deposit already sent by InstaPay is refused before calling Paymob', async () => {
  const db = data();
  Object.assign(db.outings.o1, { status: 'deposits', depositsPending: { you: true } });
  let called = false;
  await assert.rejects(
    startPaymob(
      fakeDb(db),
      'you',
      { outingId: 'o1', kind: 'deposit', amount: 20000, pointsUsed: 0 },
      { config, backendUrl: 'https://api.test', fetchFn: async () => (called = true) },
    ),
    (e) => e.status === 409 && e.code === 'ALREADY_PAID',
  );
  assert.equal(called, false);
});

test("start: Paymob failing gives 502 with Paymob's status and reason, no keys", async () => {
  const fetchFn = async () => ({
    ok: false,
    status: 400,
    json: async () => ({ billing_data: { email: ['Enter a valid email address.'] } }),
  });
  await assert.rejects(
    startPaymob(
      fakeDb(data()),
      'you',
      { outingId: 'o1', kind: 'share', amount: 78000, pointsUsed: 0 },
      { config, backendUrl: 'https://api.test', fetchFn },
    ),
    (e) =>
      e.status === 502 &&
      e.code === 'PAYMOB_FAILED' &&
      e.message.includes('Paymob 400: {"billing_data":{"email":["Enter a valid email address."]}}') &&
      !e.message.includes('sk_test'),
  );
});

test('webhook: a paid share is recorded once with points; the duplicate is ignored', async () => {
  const database = fakeDb(data());
  const obj = transaction('o1:you:share:1', 76000);
  const body = { type: 'TRANSACTION', obj };
  const options = { hmacSecret: SECRET, now: new Date('2026-11-13T20:00:00Z') };

  const first = await handlePaymob(database, body, sign(obj), options);
  assert.equal(first.status, 200);
  assert.equal(first.json.ok, true);
  assert.equal(first.json.ignored, undefined);
  assert.equal(database.root.outings.o1.paymentStatuses.you, 'paidOnline');
  // 240 - 200 used + 76 earned.
  assert.equal(database.root.loyalty.you.points, 116);
  assert.equal(database.root.paymobTransactions['777'].result, 'paid');

  const again = await handlePaymob(database, body, sign(obj), options);
  assert.deepEqual(again, { status: 200, json: { ok: true, ignored: 'duplicate' } });
  assert.equal(database.root.loyalty.you.points, 116);
});

test('webhook: bad HMAC is 401 and changes nothing', async () => {
  const database = fakeDb(data());
  const obj = transaction('o1:you:share:1', 78000);
  const result = await handlePaymob(database, { obj }, 'bad', { hmacSecret: SECRET });
  assert.equal(result.status, 401);
  assert.equal(database.root.outings.o1.paymentStatuses.you, undefined);
});

test('webhook: unsuccessful and pending transactions are ignored', async () => {
  const database = fakeDb(data());
  for (const extra of [{ success: false }, { pending: true }]) {
    const obj = transaction('o1:you:share:1', 78000, extra);
    const result = await handlePaymob(database, { obj }, sign(obj), { hmacSecret: SECRET });
    assert.deepEqual(result, { status: 200, json: { ok: true, ignored: 'not paid' } });
  }
  assert.equal(database.root.outings.o1.paymentStatuses.you, undefined);
  assert.equal(database.root.paymobTransactions, undefined);
});

test('webhook: the reference comes from the signed order id, not merchant_order_id', async () => {
  const database = fakeDb(data());
  // Edited merchant_order_id pointing at Sara: still pays order 555 (You).
  const obj = transaction('o1:sara:share:1', 76000);
  const result = await handlePaymob(database, { type: 'TRANSACTION', obj }, sign(obj), {
    hmacSecret: SECRET,
  });
  assert.equal(result.status, 200);
  assert.equal(database.root.outings.o1.paymentStatuses.you, 'paidOnline');
  assert.equal(database.root.outings.o1.paymentStatuses.sara, 'cashPending');
});

test('webhook: an unknown order or a non-transaction is ignored', async () => {
  const database = fakeDb(data());
  const unknown = transaction('o1:you:share:1', 76000, { order: { id: 999 } });
  assert.deepEqual(
    await handlePaymob(database, { obj: unknown }, sign(unknown), { hmacSecret: SECRET }),
    { status: 200, json: { ok: true, ignored: 'unknown order' } },
  );
  const obj = transaction('o1:you:share:1', 76000);
  assert.deepEqual(
    await handlePaymob(database, { type: 'TOKEN', obj }, sign(obj), { hmacSecret: SECRET }),
    { status: 200, json: { ok: true, ignored: 'not a transaction' } },
  );
  assert.equal(database.root.outings.o1.paymentStatuses.you, undefined);
  assert.equal(database.root.paymobTransactions, undefined);
});

test('webhook: a charge that cannot be recorded answers 200 and notes the code', async () => {
  const start = data();
  start.outings.o1.paymentStatuses.you = 'cashPending';
  const database = fakeDb(start);
  const obj = transaction('o1:you:share:1', 76000);
  const result = await handlePaymob(database, { obj }, sign(obj), { hmacSecret: SECRET });
  assert.deepEqual(result, { status: 200, json: { ok: true, ignored: 'ALREADY_PAID' } });
  assert.equal(database.root.paymobTransactions['777'].result, 'ALREADY_PAID');
  assert.equal(database.root.loyalty.you.points, 240);
});

test('webhook: an unexpected error frees the claim so the retry is handled', async () => {
  const database = fakeDb(data());
  const broken = {
    ref: (path = '') => {
      const real = database.ref(path);
      // The payment's multi-path update fails once (database down).
      if (path === '') {
        return { ...real, update: async () => Promise.reject(new Error('down')) };
      }
      return real;
    },
  };
  const obj = transaction('o1:you:share:1', 76000);
  await assert.rejects(handlePaymob(broken, { obj }, sign(obj), { hmacSecret: SECRET }), /down/);
  assert.equal(database.root.paymobTransactions?.['777'], undefined);

  const retry = await handlePaymob(database, { obj }, sign(obj), { hmacSecret: SECRET });
  assert.equal(retry.json.ignored, undefined);
  assert.equal(database.root.outings.o1.paymentStatuses.you, 'paidOnline');
});

test('webhook: the last deposit books the outing', async () => {
  const start = data();
  const o1 = start.outings.o1;
  o1.status = 'deposits';
  delete o1.closedBill;
  delete o1.paymentStatuses;
  o1.depositsPaid = { sara: true, omar: true, ali: true };
  start.paymobOrders = {
    556: { reference: 'o1:you:deposit:1', outingId: 'o1', uid: 'you', kind: 'deposit', pointsUsed: 0 },
  };
  const database = fakeDb(start);
  const obj = transaction('o1:you:deposit:1', 20000, { id: 778, order: { id: 556 } });
  const result = await handlePaymob(database, { obj }, sign(obj), { hmacSecret: SECRET });
  assert.equal(result.status, 200);
  assert.equal(result.json.outingStatus, 'confirmed');
  assert.equal(database.root.outings.o1.depositsPaid.you, true);
  assert.equal(database.root.outings.o1.status, 'confirmed');
  // 240 + 20 earned (1 point per 10 EGP).
  assert.equal(database.root.loyalty.you.points, 260);
});

test('done page says whether the payment went through', () => {
  const page = (query) => {
    let html = '';
    const res = {
      setHeader() {},
      status() {
        return this;
      },
      send(text) {
        html = text;
      },
    };
    doneHandler({ query }, res);
    return html;
  };
  assert.match(page({ success: 'true' }), /Payment received\. Go back to 5rooga\./);
  assert.match(page({ success: 'false' }), /Payment didn't go through\./);
});
