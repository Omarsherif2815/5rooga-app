import { test, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import { askJson, forgetPickedModel, modelsToTry, pickNewestFlash } from '../lib/gemini.js';

// A fake Google client: `answers` maps a model name to an error to throw or
// a JSON text to return; `list` is what models.list() gives (or an Error).
// Records the models it was asked with and how often the list was read.
function fakeAi(answers, list = []) {
  const asked = [];
  const calls = { list: 0 };
  const make = () => ({
    models: {
      async generateContent({ model }) {
        asked.push(model);
        const answer = answers[model];
        if (answer instanceof Error) throw answer;
        if (answer === undefined) throw googleError(404);
        return { text: answer };
      },
      async list() {
        calls.list++;
        if (list instanceof Error) throw list;
        // The real pager is async-iterable; an array works the same in for await.
        return list;
      },
    },
  });
  return { make, asked, calls };
}

function googleError(status) {
  const e = new Error(`Google ${status}`);
  e.status = status;
  return e;
}

// A model as models.list() describes it.
function listed(name, actions = ['generateContent', 'countTokens']) {
  return { name: `models/${name}`, supportedActions: actions };
}

const googleList = [
  listed('gemini-2.0-flash'),
  listed('gemini-3-flash-preview-tts'),
  listed('gemini-3-flash-lite-preview'),
  listed('gemini-3-flash-preview'),
  listed('gemini-3-pro-preview'),
  listed('gemini-4-flash', ['embedContent']),
  listed('gemini-flash-latest'),
];

let saved;
beforeEach(() => {
  saved = {
    key: process.env.GEMINI_API_KEY,
    model: process.env.GEMINI_MODEL,
    log: console.log,
    error: console.error,
  };
  forgetPickedModel();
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

test('GEMINI_MODEL is tried first, then the default model', () => {
  assert.deepEqual(modelsToTry(), ['gemini-2.5-flash']);
  process.env.GEMINI_MODEL = 'my-model';
  assert.deepEqual(modelsToTry(), ['my-model', 'gemini-2.5-flash']);
});

test('the newest flash model that can generateContent is picked', () => {
  // Version 3 beats 2.0 and "latest"; tts is skipped; 4 can't generateContent;
  // the shorter "gemini-3-flash-preview" beats "gemini-3-flash-lite-preview".
  assert.equal(pickNewestFlash(googleList), 'gemini-3-flash-preview');
  assert.equal(pickNewestFlash(googleList, ['gemini-3-flash-preview']), 'gemini-3-flash-lite-preview');
  assert.equal(pickNewestFlash([listed('gemini-3-pro-preview')]), null);
});

test('the first model that answers is used without listing models', async () => {
  const ai = fakeAi({ 'gemini-2.5-flash': '{"ok":true}' });
  assert.deepEqual(await askJson('hi', {}, ai.make), { ok: true });
  assert.deepEqual(ai.asked, ['gemini-2.5-flash']);
  assert.equal(ai.calls.list, 0);
});

test('a 404 lists the models, retries once with the pick and remembers it', async () => {
  process.env.GEMINI_MODEL = 'old-model';
  const ai = fakeAi({ 'gemini-3-flash-preview': '{"n":3}' }, googleList);
  assert.deepEqual(await askJson('hi', {}, ai.make), { n: 3 });
  assert.deepEqual(ai.asked, ['old-model', 'gemini-2.5-flash', 'gemini-3-flash-preview']);
  assert.equal(ai.calls.list, 1);

  // The next question uses the remembered model (GEMINI_MODEL still first).
  delete process.env.GEMINI_MODEL;
  assert.deepEqual(modelsToTry(), ['gemini-3-flash-preview']);
  assert.deepEqual(await askJson('again', {}, ai.make), { n: 3 });
  assert.equal(ai.calls.list, 1);
});

test('when no model is found the answer is 502 AI_NO_MODEL', async () => {
  const ai = fakeAi({}, googleList);
  await assert.rejects(askJson('hi', {}, ai.make), {
    status: 502,
    code: 'AI_NO_MODEL',
    message: "The AI model wasn't found (Google: 404). Set GEMINI_MODEL to a current model.",
  });
  // The default, then one retry with the picked model.
  assert.deepEqual(ai.asked, ['gemini-2.5-flash', 'gemini-3-flash-preview']);
});

test('a failing models.list still answers 502 AI_NO_MODEL', async () => {
  const ai = fakeAi({}, googleError(500));
  await assert.rejects(askJson('hi', {}, ai.make), { status: 502, code: 'AI_NO_MODEL' });
  assert.deepEqual(ai.asked, ['gemini-2.5-flash']);
});

test('other errors stop without listing or trying another model', async () => {
  process.env.GEMINI_MODEL = 'my-model';
  const ai = fakeAi({ 'my-model': googleError(400), 'gemini-2.5-flash': '{}' }, googleList);
  await assert.rejects(askJson('hi', {}, ai.make), {
    status: 502,
    code: 'AI_FAILED',
    message: "The AI couldn't answer (Google: 400).",
  });
  assert.deepEqual(ai.asked, ['my-model']);
  assert.equal(ai.calls.list, 0);
});

test('a timeout is 504 AI_TIMEOUT', async () => {
  const timeout = new Error('slow');
  timeout.name = 'TimeoutError';
  const ai = fakeAi({ 'gemini-2.5-flash': timeout });
  await assert.rejects(askJson('hi', {}, ai.make), { status: 504, code: 'AI_TIMEOUT' });
});
