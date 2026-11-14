// Paymob (Egypt) in TEST MODE: pure helpers used by api/payments/paymob/*.
// No network here, so everything can be tested.
// Docs: developers.paymob.com (Create Intention, Unified Checkout, HMAC).
// Money is int piastres; Paymob's "amount" in cents is the same number.
import { createHmac, timingSafeEqual } from 'node:crypto';
import { HttpError } from './http.js';

export const INTENTION_URL = 'https://accept.paymob.com/v1/intention/';
export const CHECKOUT_URL = 'https://accept.paymob.com/unifiedcheckout/';

// The env vars this needs. Missing → 503 PAYMOB_NOT_SET_UP.
export function paymobConfig(env = process.env) {
  const config = {
    secretKey: env.PAYMOB_SECRET_KEY,
    publicKey: env.PAYMOB_PUBLIC_KEY,
    integrationId: Number(env.PAYMOB_CARD_INTEGRATION_ID),
    hmacSecret: env.PAYMOB_HMAC_SECRET,
  };
  if (!config.secretKey || !config.publicKey || !config.integrationId || !config.hmacSecret) {
    throw new HttpError(503, 'PAYMOB_NOT_SET_UP', "Card payments aren't set up on the server yet.");
  }
  return config;
}

// "outingId:uid:kind:timestamp", sent as special_reference and returned in
// the callback as order.merchant_order_id. The timestamp keeps it unique
// (Paymob refuses a reference it has seen before).
export function makeReference(outingId, uid, kind, timestamp = Date.now()) {
  return `${outingId}:${uid}:${kind}:${timestamp}`;
}

// The reverse of makeReference, or null when it isn't one of ours.
export function parseReference(reference) {
  const parts = String(reference ?? '').split(':');
  if (parts.length !== 4) return null;
  const [outingId, uid, kind, timestamp] = parts;
  if (!outingId || !uid || (kind !== 'share' && kind !== 'deposit')) return null;
  return { outingId, uid, kind, timestamp: Number(timestamp) };
}

// Used only when the member has no phone or email saved (Paymob refuses
// an empty phone number and "NA" for email and phone).
export const PLACEHOLDER_PHONE = '+201000000000';
export const PLACEHOLDER_EMAIL = 'member@5rooga.app';

// The payer's billing data from their users/{uid} record: real email, mobile
// and name. The name is split at the first space; a one-word name is used
// for both first and last name.
export function billingFor(user = {}, fallbackName = '') {
  const name = String(user.name || fallbackName || 'Member').trim();
  const space = name.indexOf(' ');
  const firstName = space === -1 ? name : name.slice(0, space);
  const lastName = space === -1 ? name : name.slice(space + 1).trim();
  return {
    first_name: firstName,
    last_name: lastName,
    email: user.email || PLACEHOLDER_EMAIL,
    phone_number: user.phone ? internationalPhone(user.phone) : PLACEHOLDER_PHONE,
  };
}

// "01012345678" (how the app saves it) as "+201012345678", the same
// international format as PLACEHOLDER_PHONE.
export function internationalPhone(phone) {
  return phone.startsWith('0') ? `+2${phone}` : phone;
}

// The Create Intention request body (fields checked against
// developers.paymob.com "Create Intention").
export function buildIntention({
  amountPiastres,
  reference,
  integrationId,
  notificationUrl,
  redirectionUrl,
  billing = billingFor(),
}) {
  const label = reference.split(':')[2] === 'deposit' ? '5rooga deposit' : '5rooga share';
  return {
    amount: amountPiastres,
    currency: 'EGP',
    payment_methods: [integrationId],
    items: [{ name: label, amount: amountPiastres, quantity: 1 }],
    billing_data: billing,
    special_reference: reference,
    notification_url: notificationUrl,
    redirection_url: redirectionUrl,
  };
}

// Paymob's short reason from an error answer, for the message the app shows.
// Paymob answers { detail: "..." } or field errors like
// { billing_data: { phone_number: ["This field is required."] } }.
// Only Paymob's answer is used, never our keys. Cut to 150 characters.
export function paymobReason(data) {
  let reason = '';
  if (typeof data?.detail === 'string') {
    reason = data.detail;
  } else if (typeof data?.message === 'string') {
    reason = data.message;
  } else if (data && typeof data === 'object' && Object.keys(data).length > 0) {
    // Field errors: Paymob's answer as it is.
    reason = JSON.stringify(data);
  }
  return reason.length > 150 ? `${reason.slice(0, 147)}...` : reason;
}

// The Unified Checkout page the app opens in the browser.
export function checkoutUrl(publicKey, clientSecret) {
  const query = new URLSearchParams({ publicKey, clientSecret });
  return `${CHECKOUT_URL}?${query}`;
}

// The fields of the "transaction processed" callback (obj), in the order
// Paymob documents for the HMAC.
export const HMAC_FIELDS = [
  'amount_cents',
  'created_at',
  'currency',
  'error_occured',
  'has_parent_transaction',
  'id',
  'integration_id',
  'is_3d_secure',
  'is_auth',
  'is_capture',
  'is_refunded',
  'is_standalone_payment',
  'is_voided',
  'order.id',
  'owner',
  'pending',
  'source_data.pan',
  'source_data.sub_type',
  'source_data.type',
  'success',
];

// The string Paymob signs: the values one after another (true/false as text).
export function hmacString(obj) {
  return HMAC_FIELDS.map((path) => {
    const value = path.split('.').reduce((node, key) => node?.[key], obj);
    return value == null ? '' : String(value);
  }).join('');
}

// True when `hmac` (hex, from the ?hmac= query) is HMAC-SHA512 of the
// callback's fields with our secret.
export function verifyHmac(obj, hmac, secret) {
  if (!obj || typeof hmac !== 'string' || !secret) return false;
  const expected = createHmac('sha512', secret).update(hmacString(obj)).digest('hex');
  const given = hmac.toLowerCase();
  if (given.length !== expected.length) return false;
  return timingSafeEqual(Buffer.from(given), Buffer.from(expected));
}

// True only for a finished, successful payment (not pending, not a refund
// or void, no error).
export function isPaidTransaction(obj) {
  return (
    obj?.success === true &&
    obj.pending === false &&
    obj.error_occured !== true &&
    obj.is_refunded !== true &&
    obj.is_voided !== true &&
    Number.isInteger(obj.amount_cents)
  );
}
