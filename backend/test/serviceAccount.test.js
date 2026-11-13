import { test } from 'node:test';
import assert from 'node:assert/strict';

import { parseServiceAccount } from '../lib/firebaseAdmin.js';

const key = {
  type: 'service_account',
  client_email: 'admin@test.iam.gserviceaccount.com',
  private_key: '-----BEGIN PRIVATE KEY-----\nabc\n-----END PRIVATE KEY-----\n',
};

test('reads the key file as one line or pretty-printed', () => {
  assert.deepEqual(parseServiceAccount(JSON.stringify(key)), key);
  assert.deepEqual(parseServiceAccount(JSON.stringify(key, null, 2)), key);
});

test('reads common pasting mistakes', () => {
  // Wrapped in quotes.
  assert.deepEqual(parseServiceAccount(`'${JSON.stringify(key)}'`), key);
  // Real line breaks inside private_key instead of \n.
  const broken = JSON.stringify(key).replace(/\\n/g, '\n');
  assert.deepEqual(parseServiceAccount(broken), key);
  // Escaped quotes.
  assert.deepEqual(parseServiceAccount(JSON.stringify(JSON.stringify(key)).slice(1, -1)), key);
});

test('anything else is not a key', () => {
  assert.equal(parseServiceAccount(''), null);
  assert.equal(parseServiceAccount(undefined), null);
  assert.equal(parseServiceAccount('{"type": "service_account"}'), null);
  assert.equal(parseServiceAccount('{not json'), null);
});
