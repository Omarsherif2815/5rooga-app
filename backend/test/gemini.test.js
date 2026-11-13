import { test, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import { askJson, modelsToTry } from '../lib/gemini.js';

// A fake Google client: `answers` maps a model name to an error to throw or
// a JSON text to return. Records the models it was asked with.
function fakeAi(answers) {
  const asked = [];
  const make = () => ({
    models: {
      async generateContent({ model }) {
        asked.push(model);
        const answer = answers[model];
        if (answer instanceof Error) throw answer;
        if (answer === undefined) throw googleError(404);
        return { text: answer };
      },
    },
  });
  return { make, asked };
}

function googleError(status) {
  const e = new Error(`Google ${status}`);
  e.status = status;
  return e;
}

let saved;
beforeEach(() => {
  saved = {
    key: process.env.GEMINI_API_KEY,
    model: process.env.GEMINI_MODEL,
    log: console.log,
    error: console.error,
  };
  process.env.GEMINI_API_KEY = 'test-key';
  delete process.env.GEMINI_MODEL;
  console.log = () => {};
  console.error = () => {};
});
afterEach(() => {
  console.log = saved.log;
  console.error = saved.error;
  for (const [name, value] of [
    ['GEMINI_API_KEY', saved.key],
    ['GEMINI_MODEL', saved.model],
  ]) {
    if (value === undefined) delete process.env[name];
    else process.env[name] = value;
  }
});

test('without GEMINI_MODEL the fallbacks are tried in order', () => {
  assert.deepEqual(modelsToTry(), ['gemini-2.5-flash', 'gemini-2.0-flash']);
  process.env.GEMINI_MODEL = 'my-model';
  assert.deepEqual(modelsToTry(), ['my-model', 'gemini-2.5-flash', 'gemini-2.0-flash']);
});

test('the first model that answers is used', async () => {
  const ai = fakeAi({ 'gemini-2.5-flash': '{"ok":true}' });
  assert.deepEqual(await askJson('hi', {}, ai.make), { ok: true });
  assert.deepEqual(ai.asked, ['gemini-2.5-flash']);
});

test('a 404 (model not found) moves on to the next model', async () => {
  process.env.GEMINI_MODEL = 'gemini-flash-latest';
  const ai = fakeAi({
    'gemini-flash-latest': googleError(404),
    'gemini-2.5-flash': googleError(404),
    'gemini-2.0-flash': '{"n":2}',
  });
  assert.deepEqual(await askJson('hi', {}, ai.make), { n: 2 });
  assert.deepEqual(ai.asked, ['gemini-flash-latest', 'gemini-2.5-flash', 'gemini-2.0-flash']);
});

test('when every model is missing the answer is 502 AI_NO_MODEL', async () => {
  const ai = fakeAi({});
  await assert.rejects(askJson('hi', {}, ai.make), {
    status: 502,
    code: 'AI_NO_MODEL',
    message: "The AI model wasn't found (Google: 404). Set GEMINI_MODEL to a current model.",
  });
  assert.equal(ai.asked.length, 2);
});

test('other errors stop without trying the next model', async () => {
  const ai = fakeAi({ 'gemini-2.5-flash': googleError(400), 'gemini-2.0-flash': '{}' });
  await assert.rejects(askJson('hi', {}, ai.make), {
    status: 502,
    code: 'AI_FAILED',
    message: "The AI couldn't answer (Google: 400).",
  });
  assert.deepEqual(ai.asked, ['gemini-2.5-flash']);
});

test('a timeout is 504 AI_TIMEOUT', async () => {
  const timeout = new Error('slow');
  timeout.name = 'TimeoutError';
  const ai = fakeAi({ 'gemini-2.5-flash': timeout });
  await assert.rejects(askJson('hi', {}, ai.make), { status: 504, code: 'AI_TIMEOUT' });
});
