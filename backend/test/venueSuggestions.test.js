import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  averageDishEgp,
  compactVenues,
  answerSchema,
  checkAnswer,
  readRequest,
  readFavourites,
  suggestVenues,
} from '../lib/venueSuggestions.js';
import { askJson } from '../lib/gemini.js';
import handler from '../api/ai/venue-suggestions.js';

// Three venues from the seed (prices and deposits in piastres).
const venues = {
  'cafe-nile': {
    name: 'Café Nile',
    area: 'Zamalek',
    kind: 'restaurant',
    deposit: 20000,
    lat: 30.0609,
    lng: 31.2234,
  },
  'smash-padel': {
    name: 'Zamalek Smash Padel',
    area: 'Zamalek',
    kind: 'padel',
    deposit: 10000,
    lat: 30.0665,
    lng: 31.216,
  },
  'puzzle-box': {
    name: 'Puzzle Box',
    area: 'New Cairo',
    kind: 'escapeRoom',
    deposit: 20000,
    lat: 30.0074,
    lng: 31.4913,
  },
};
const menus = {
  'cafe-nile': {
    mezze: { name: 'Mezze platter', price: 24000, available: true },
    grill: { name: 'Mixed grill', price: 28500, available: true },
    ribeye: { name: 'Ribeye steak', price: 46500, available: false },
  },
};

test('average dish price uses available dishes only, in whole EGP', () => {
  assert.equal(averageDishEgp(menus['cafe-nile']), 263); // (240 + 285) / 2 = 262.5
  assert.equal(averageDishEgp(undefined), null);
});

test('Gemini gets a compact list, closest first when near is given', () => {
  const list = compactVenues(venues, menus, { lat: 30.06, lng: 31.22 });
  assert.deepEqual(
    list.map((v) => v.id),
    ['cafe-nile', 'smash-padel', 'puzzle-box'],
  );
  assert.deepEqual(Object.keys(list[0]), [
    'id',
    'name',
    'kind',
    'area',
    'averageDishEgp',
    'depositEgp',
    'distanceKm',
  ]);
  assert.equal(list[0].depositEgp, 200);
  assert.ok(list[2].distanceKm > 20);

  // Without near there is no distance; never more than 30 venues.
  assert.equal(compactVenues(venues, menus, null)[0].distanceKm, undefined);
  const many = {};
  for (let i = 0; i < 40; i++) many[`v${i}`] = { name: `Venue ${i}` };
  assert.equal(compactVenues(many, {}, null).length, 30);
});

test('venueId is an enum of our venue ids', () => {
  const schema = answerSchema(['cafe-nile', 'smash-padel']);
  assert.deepEqual(schema.properties.suggestions.items.properties.venueId.enum, [
    'cafe-nile',
    'smash-padel',
  ]);
});

test('unknown ids and duplicates are dropped, and at most 3 are kept', () => {
  const ids = ['a', 'b', 'c', 'd'];
  const result = checkAnswer(
    {
      suggestions: [
        { venueId: 'made-up', reason: 'Invented' },
        { venueId: 'a', reason: ' Cheap ' },
        { venueId: 'a', reason: 'Again' },
        { venueId: 'b', reason: 'Active' },
        { venueId: 'c' },
        { venueId: 'd', reason: 'One too many' },
      ],
    },
    ids,
  );
  assert.deepEqual(result, {
    suggestions: [
      { venueId: 'a', reason: 'Cheap' },
      { venueId: 'b', reason: 'Active' },
      { venueId: 'c', reason: '' },
    ],
  });
  assert.deepEqual(checkAnswer(null, ids), { suggestions: [] });
});

test('readRequest checks the prompt, groupSize and near', () => {
  assert.deepEqual(readRequest({ prompt: ' Padel ' }), {
    prompt: 'Padel',
    groupSize: null,
    near: null,
  });
  assert.deepEqual(readRequest({ prompt: 'x', groupSize: 5, near: { lat: 30, lng: 31 } }), {
    prompt: 'x',
    groupSize: 5,
    near: { lat: 30, lng: 31 },
  });
  assert.throws(() => readRequest({ prompt: '  ' }), { status: 400 });
  assert.throws(() => readRequest({ prompt: 'x'.repeat(301) }), { status: 400 });
  assert.throws(() => readRequest({ prompt: 'x', groupSize: 2.5 }), { status: 400 });
  assert.throws(() => readRequest({ prompt: 'x', near: { lat: '30' } }), { status: 400 });
});

test('suggestVenues asks Gemini with the venue list and checks the answer', async () => {
  let sentPrompt = '';
  let sentSchema = null;
  const fakeAsk = async (prompt, schema) => {
    sentPrompt = prompt;
    sentSchema = schema;
    return {
      suggestions: [
        { venueId: 'smash-padel', reason: 'Active, 100 EGP deposit, in Zamalek' },
        { venueId: 'nowhere', reason: 'Not ours' },
      ],
    };
  };
  const request = readRequest({ prompt: 'Something active for 5', groupSize: 5 });
  const result = await suggestVenues(venues, menus, request, fakeAsk);

  assert.deepEqual(result, {
    suggestions: [{ venueId: 'smash-padel', reason: 'Active, 100 EGP deposit, in Zamalek' }],
  });
  assert.match(sentPrompt, /Zamalek Smash Padel/);
  assert.match(sentPrompt, /Group size: 5/);
  assert.equal(sentSchema.properties.suggestions.items.properties.venueId.enum.length, 3);
});

test('favourites (list or set) are optional and go into the prompt', async () => {
  assert.deepEqual(readFavourites(['padel', ' cafés ', 3, '']), ['padel', 'cafés']);
  assert.deepEqual(readFavourites({ bowling: true, padel: false }), ['bowling']);
  assert.deepEqual(readFavourites(null), []);

  const prompts = [];
  const fakeAsk = async (prompt) => {
    prompts.push(prompt);
    return { suggestions: [] };
  };
  const request = readRequest({ prompt: 'Anything' });
  await suggestVenues(venues, menus, request, fakeAsk, { padel: true });
  await suggestVenues(venues, menus, request, fakeAsk);
  assert.match(prompts[0], /favourite kinds of places: \["padel"\]/);
  assert.doesNotMatch(prompts[1], /favourite/);
});

test('no venues means no suggestions, without asking Gemini', async () => {
  const neverAsk = async () => assert.fail('Gemini should not be asked');
  assert.deepEqual(await suggestVenues(null, null, readRequest({ prompt: 'x' }), neverAsk), {
    suggestions: [],
  });
});

test('without GEMINI_API_KEY the answer is 503 AI_NOT_SET_UP', async () => {
  const saved = process.env.GEMINI_API_KEY;
  delete process.env.GEMINI_API_KEY;
  try {
    await assert.rejects(suggestVenues(venues, menus, readRequest({ prompt: 'x' }), askJson), {
      status: 503,
      code: 'AI_NOT_SET_UP',
    });
  } finally {
    if (saved !== undefined) process.env.GEMINI_API_KEY = saved;
  }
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
      { method: 'POST', headers: { authorization: 'Bearer token' }, body: { prompt: 'Padel' } },
      res,
    );
    assert.equal(res.statusCode, 503);
    assert.equal(res.body.error, 'NOT_SET_UP');
  } finally {
    if (saved !== undefined) process.env.FIREBASE_SERVICE_ACCOUNT = saved;
  }
});

test('the endpoint checks the body first and allows POST only', async () => {
  const res = fakeRes();
  await handler({ method: 'POST', headers: {}, body: {} }, res);
  assert.equal(res.statusCode, 400);
  assert.equal(res.body.error, 'BAD_INPUT');

  const get = fakeRes();
  await handler({ method: 'GET', headers: {} }, get);
  assert.equal(get.statusCode, 405);
});
