import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  goingMembers,
  answerSchema,
  checkAnswer,
  readRequest,
  suggestSplitRules,
} from '../lib/splitRules.js';
import handler from '../api/ai/split-rules.js';

// You organizes; Sara, Omar and Ali joined; Mariam declined.
function outing(extra = {}) {
  return {
    organizerId: 'you',
    members: {
      you: { name: 'Youssef', position: 0 },
      sara: { name: 'Sara', position: 1 },
      omar: { name: 'Omar', position: 2 },
      ali: { name: 'Ali', position: 3 },
      mariam: { name: 'Mariam', position: 4 },
    },
    joined: { sara: true, omar: true, ali: true },
    declined: { mariam: true },
    ...extra,
  };
}

test('Gemini only gets the going members, and memberId is an enum of their ids', () => {
  const members = goingMembers(outing());
  assert.deepEqual(members, [
    { id: 'you', name: 'Youssef' },
    { id: 'sara', name: 'Sara' },
    { id: 'omar', name: 'Omar' },
    { id: 'ali', name: 'Ali' },
  ]);
  const schema = answerSchema(members);
  assert.deepEqual(schema.properties.exceptions.items.properties.memberId.enum, [
    'you',
    'sara',
    'omar',
    'ali',
  ]);
});

test('a birthday becomes an exception with a note', () => {
  const result = checkAnswer(outing(), {
    exceptions: [{ memberId: 'omar', reason: ' Birthday ' }],
    ignored: ['Sara covers Mariam (not supported)'],
  });
  assert.deepEqual(result, {
    exceptions: [{ memberId: 'omar', reason: 'Birthday' }],
    note: 'Omar pays 0 (Birthday).',
    ignored: ['Sara covers Mariam (not supported)'],
  });
});

test('unknown, declined, already paid, bad reasons and duplicates are dropped', () => {
  const result = checkAnswer(outing({ paymentStatuses: { ali: 'paidOnline' } }), {
    exceptions: [
      { memberId: 'stranger', reason: 'Birthday' },
      { memberId: 'mariam', reason: 'Birthday' },
      { memberId: 'ali', reason: 'Birthday' },
      { memberId: 'sara', reason: '' },
      { memberId: 'you', reason: 'x'.repeat(31) },
      { memberId: 'omar', reason: 'Birthday' },
      { memberId: 'omar', reason: 'Again' },
    ],
    ignored: [],
  });
  assert.deepEqual(result.exceptions, [{ memberId: 'omar', reason: 'Birthday' }]);
  assert.equal(result.ignored.length, 5);
});

test('cash pending can still be an exception (not paid yet)', () => {
  const result = checkAnswer(outing({ paymentStatuses: { sara: 'cashPending' } }), {
    exceptions: [{ memberId: 'sara', reason: 'Treat' }],
    ignored: [],
  });
  assert.deepEqual(result.exceptions, [{ memberId: 'sara', reason: 'Treat' }]);
});

test('everyone exempt is refused: someone has to pay', () => {
  const result = checkAnswer(outing(), {
    exceptions: ['you', 'sara', 'omar', 'ali'].map((id) => ({ memberId: id, reason: 'Gift' })),
    ignored: [],
  });
  assert.deepEqual(result.exceptions, []);
  assert.equal(result.note, '');
  assert.deepEqual(result.ignored, ['Everyone paying 0 (someone has to pay)']);
});

test('a missing or broken answer gives no exceptions', () => {
  assert.deepEqual(checkAnswer(outing(), null), { exceptions: [], note: '', ignored: [] });
});

test('readRequest checks the outing id and the 300 character limit', () => {
  assert.deepEqual(readRequest({ outingId: '-Nx1', text: ' Omar pays 0 ' }), {
    outingId: '-Nx1',
    text: 'Omar pays 0',
  });
  assert.throws(() => readRequest({ outingId: 'a/b', text: 'hi' }), { status: 400 });
  assert.throws(() => readRequest({ outingId: '-Nx1', text: '   ' }), { status: 400 });
  assert.throws(() => readRequest({ outingId: '-Nx1', text: 'x'.repeat(301) }), {
    status: 400,
  });
});

test('only the organizer may ask, and Gemini gets the names, not prices', async () => {
  let sentPrompt = '';
  const fakeAsk = async (prompt) => {
    sentPrompt = prompt;
    return { exceptions: [{ memberId: 'omar', reason: 'Birthday' }], ignored: [] };
  };
  const o = outing({ closedBill: { leftToPay: 233300 } });

  const result = await suggestSplitRules(o, 'you', "It's Omar's birthday", fakeAsk);
  assert.deepEqual(result.exceptions, [{ memberId: 'omar', reason: 'Birthday' }]);
  assert.match(sentPrompt, /Omar/);
  assert.doesNotMatch(sentPrompt, /233300|Mariam/);

  await assert.rejects(suggestSplitRules(o, 'sara', 'x', fakeAsk), {
    status: 403,
    code: 'NOT_ORGANIZER',
  });
  await assert.rejects(suggestSplitRules(null, 'you', 'x', fakeAsk), { status: 404 });
});

// A tiny stand-in for Vercel's response object.
function fakeRes() {
  return {
    statusCode: 0,
    body: null,
    headers: {},
    setHeader(k, v) {
      this.headers[k] = v;
    },
    status(code) {
      this.statusCode = code;
      return this;
    },
    json(body) {
      this.body = body;
      return this;
    },
  };
}

test('the endpoint answers 503 NOT_SET_UP without the Firebase env vars', async () => {
  const saved = process.env.FIREBASE_SERVICE_ACCOUNT;
  delete process.env.FIREBASE_SERVICE_ACCOUNT;
  try {
    const res = fakeRes();
    await handler(
      {
        method: 'POST',
        headers: { authorization: 'Bearer token' },
        body: { outingId: '-Nx1', text: 'Omar pays 0' },
      },
      res,
    );
    assert.equal(res.statusCode, 503);
    assert.equal(res.body.error, 'NOT_SET_UP');
  } finally {
    if (saved !== undefined) process.env.FIREBASE_SERVICE_ACCOUNT = saved;
  }
});

test('the endpoint checks the body before anything else', async () => {
  const res = fakeRes();
  await handler({ method: 'POST', headers: {}, body: { outingId: '-Nx1' } }, res);
  assert.equal(res.statusCode, 400);
  assert.equal(res.body.error, 'BAD_INPUT');

  const get = fakeRes();
  await handler({ method: 'GET', headers: {} }, get);
  assert.equal(get.statusCode, 405);
});
