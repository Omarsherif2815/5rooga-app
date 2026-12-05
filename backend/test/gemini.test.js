import { test, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import {
  askJson,
  forgetModels,
  modelsToTry,
  pickNewestFlash,
  thinkingFor,
} from '../lib/gemini.js';

// A fake Google client: `answers` maps a model name to an error to throw or
// a JSON text to return; `list` is what models.list() gives (or an Error).
// Records the models it was asked with and how often the list was read.
function fakeAi(answers, list = []) {
  const asked = [];
  const configs = [];
  const calls = { list: 0 };
  const make = () => ({
    models: {
      async generateContent({ model, config }) {
        asked.push(model);
        configs.push(config);
        const answer = answers[model];
        // A function decides from the config (e.g. refuses the thinking setting).
        if (typeof answer === 'function') return answer(config);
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
  return { make, asked, configs, calls };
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
  forgetModels();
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

const DEFAULTS = ['gemini-flash-latest', 'gemini-2.5-flash', 'gemini-2.5-flash-lite'];

test('GEMINI_MODEL is tried first, then the default models', () => {
  assert.deepEqual(modelsToTry(), DEFAULTS);
  process.env.GEMINI_MODEL = 'my-model';
  assert.deepEqual(modelsToTry(), ['my-model', ...DEFAULTS]);
});

test('stable flash models come before previews, then the newest', () => {
  // Stable "gemini-flash-latest" beats the newer previews; tts is skipped;
  // 4 can't generateContent.
  assert.equal(pickNewestFlash(googleList), 'gemini-2.0-flash');
  const previews = googleList.filter((m) => /preview/.test(m.name));
  // Among previews: version 3, and the shorter name before "lite".
  assert.equal(pickNewestFlash(previews), 'gemini-3-flash-preview');
  assert.equal(
    pickNewestFlash(previews, ['gemini-3-flash-preview']),
    'gemini-3-flash-lite-preview',
  );
  assert.equal(pickNewestFlash([listed('gemini-3-pro-preview')]), null);
});

test('thinking is turned off or set to the minimum for each model', () => {
  assert.deepEqual(thinkingFor('gemini-2.5-flash'), { thinkingBudget: 0 });
  assert.deepEqual(thinkingFor('gemini-2.5-flash-lite'), { thinkingBudget: 0 });
  assert.equal(thinkingFor('gemini-2.5-pro'), undefined);
  assert.equal(thinkingFor('gemini-2.0-flash'), undefined);
  assert.deepEqual(thinkingFor('gemini-3-flash-preview'), { thinkingLevel: 'MINIMAL' });
  assert.deepEqual(thinkingFor('gemini-flash-latest'), { thinkingLevel: 'MINIMAL' });
  assert.deepEqual(thinkingFor('gemini-3-pro-preview'), { thinkingLevel: 'LOW' });
});

test("a cold start reads Google's list once and asks its best model", async () => {
  const list = [listed('gemini-flash-latest'), listed('gemini-3.8-flash')];
  const ai = fakeAi({ 'gemini-3.8-flash': '{"ok":true}' }, list);
  assert.deepEqual(await askJson('hi', {}, ai.make), { ok: true });
  // The fixed names (which may be gone for this key) are not asked.
  assert.deepEqual(ai.asked, ['gemini-3.8-flash']);
  assert.deepEqual(ai.configs[0].thinkingConfig, { thinkingLevel: 'MINIMAL' });
  assert.equal(ai.configs[0].responseMimeType, 'application/json');
  assert.equal(ai.calls.list, 1);

  // The next question goes straight to the model that answered.
  assert.deepEqual(await askJson('again', {}, ai.make), { ok: true });
  assert.deepEqual(ai.asked, ['gemini-3.8-flash', 'gemini-3.8-flash']);
  assert.equal(ai.calls.list, 1);
});

test('a GEMINI_MODEL that answers is used without listing models', async () => {
  process.env.GEMINI_MODEL = 'my-model';
  const ai = fakeAi({ 'my-model': '{"ok":1}' }, googleList);
  assert.deepEqual(await askJson('hi', {}, ai.make), { ok: 1 });
  assert.deepEqual(ai.asked, ['my-model']);
  assert.equal(ai.calls.list, 0);
});

test('a model that refuses MINIMAL thinking is asked with LOW, also next time', async () => {
  const ai = fakeAi({
    'gemini-flash-latest': (config) => {
      if (config.thinkingConfig?.thinkingLevel === 'MINIMAL') throw googleError(400);
      return { text: '{"ok":1}' };
    },
  });
  assert.deepEqual(await askJson('hi', {}, ai.make), { ok: 1 });
  assert.deepEqual(ai.asked, ['gemini-flash-latest', 'gemini-flash-latest']);
  // Never without a setting: a 3.x model would then think at the slow default.
  assert.deepEqual(ai.configs[1].thinkingConfig, { thinkingLevel: 'LOW' });

  await askJson('again', {}, ai.make);
  assert.equal(ai.asked.length, 3);
  assert.deepEqual(ai.configs[2].thinkingConfig, { thinkingLevel: 'LOW' });
});

test('a 2.5 model that refuses budget 0 is asked once without a setting', async () => {
  const ai = fakeAi({
    'gemini-flash-latest': googleError(404),
    'gemini-2.5-flash': (config) => {
      if (config.thinkingConfig) throw googleError(400);
      return { text: '{"ok":7}' };
    },
  });
  assert.deepEqual(await askJson('hi', {}, ai.make), { ok: 7 });
  assert.equal(ai.configs.at(-1).thinkingConfig, undefined);
});

test("without Google's list the fixed names are tried; a missing one is skipped later", async () => {
  const ai = fakeAi({ 'gemini-2.5-flash': '{"ok":2}' });
  assert.deepEqual(await askJson('hi', {}, ai.make), { ok: 2 });
  assert.deepEqual(ai.asked, DEFAULTS.slice(0, 2));
  assert.deepEqual(ai.configs[1].thinkingConfig, { thinkingBudget: 0 });
  assert.deepEqual(modelsToTry(), ['gemini-2.5-flash', 'gemini-2.5-flash-lite']);
});

test("a missing GEMINI_MODEL makes the server use Google's list", async () => {
  process.env.GEMINI_MODEL = 'old-model';
  const list = googleList.filter((m) => /preview/.test(m.name));
  const ai = fakeAi({ 'gemini-3-flash-preview': '{"n":3}' }, list);
  assert.deepEqual(await askJson('hi', {}, ai.make), { n: 3 });
  assert.deepEqual(ai.asked, ['old-model', 'gemini-3-flash-preview']);
  assert.equal(ai.calls.list, 1);

  // Next time old-model is skipped and the remembered model comes first.
  assert.deepEqual(modelsToTry(), ['gemini-3-flash-preview', 'gemini-3-flash-lite-preview']);
  assert.deepEqual(await askJson('again', {}, ai.make), { n: 3 });
  assert.deepEqual(ai.asked, ['old-model', 'gemini-3-flash-preview', 'gemini-3-flash-preview']);
  assert.equal(ai.calls.list, 1);
});

test('when no model is found the answer is 502 AI_NO_MODEL', async () => {
  const ai = fakeAi({}, googleList.filter((m) => /preview/.test(m.name)));
  await assert.rejects(askJson('hi', {}, ai.make), {
    status: 502,
    code: 'AI_NO_MODEL',
    message: 'No AI model is available for this server.',
  });
  assert.deepEqual(ai.asked, ['gemini-3-flash-preview', 'gemini-3-flash-lite-preview']);
  // Asked again: nothing left to try, no new calls to Google.
  await assert.rejects(askJson('hi', {}, ai.make), { code: 'AI_NO_MODEL' });
  assert.equal(ai.asked.length, 2);
});

test('a failing models.list still answers 502 AI_NO_MODEL', async () => {
  const ai = fakeAi({}, googleError(500));
  await assert.rejects(askJson('hi', {}, ai.make), { status: 502, code: 'AI_NO_MODEL' });
  assert.deepEqual(ai.asked, DEFAULTS);
});

test('other errors stop without listing or trying another model', async () => {
  process.env.GEMINI_MODEL = 'my-model';
  const ai = fakeAi({ 'my-model': googleError(400), 'gemini-flash-latest': '{}' }, googleList);
  await assert.rejects(askJson('hi', {}, ai.make), {
    status: 502,
    code: 'AI_FAILED',
    // Plain words; the model names and statuses go to the log only.
    message: "The AI couldn't answer right now.",
  });
  // Asked with MINIMAL, then LOW thinking, then it stops.
  assert.deepEqual(ai.asked, ['my-model', 'my-model']);
  assert.equal(ai.calls.list, 0);
});

test('when every model is too slow the answer is 504 AI_TIMEOUT', async () => {
  const timeout = new Error('slow');
  timeout.name = 'TimeoutError';
  const ai = fakeAi(Object.fromEntries(DEFAULTS.map((m) => [m, timeout])));
  await assert.rejects(askJson('hi', {}, ai.make), {
    status: 504,
    code: 'AI_TIMEOUT',
    message: 'The AI took too long to answer.',
  });
});

test('a model over its limit gives its turn to the next one and rests', async () => {
  const ai = fakeAi({
    'gemini-flash-latest': googleError(429),
    'gemini-2.5-flash': googleError(503),
    'gemini-2.5-flash-lite': '{"lite":true}',
  });
  assert.deepEqual(await askJson('hi', {}, ai.make), { lite: true });
  assert.deepEqual(ai.asked, DEFAULTS);
  // No hidden retries inside the library.
  assert.deepEqual(ai.configs[0].httpOptions, { retryOptions: { attempts: 1 } });
  // The 429 model is left alone for a minute; the busy (503) one is not.
  assert.deepEqual(modelsToTry(), ['gemini-2.5-flash-lite', 'gemini-2.5-flash']);
});

test('every model over its limit is 503 AI_BUSY in plain words', async () => {
  const ai = fakeAi({
    'gemini-flash-latest': googleError(429),
    'gemini-2.5-flash': googleError(429),
    'gemini-2.5-flash-lite': googleError(429),
  });
  const busy = {
    status: 503,
    code: 'AI_BUSY',
    message: 'The AI is busy right now. Try again in a minute.',
  };
  await assert.rejects(askJson('hi', {}, ai.make), busy);
  // Straight away again: they all rest, so Google isn't asked.
  await assert.rejects(askJson('hi', {}, ai.make), busy);
  assert.deepEqual(ai.asked, DEFAULTS);
});

test('a model that hangs gives its turn to the next one', async () => {
  const hang = (config) =>
    new Promise((_, reject) => {
      config.abortSignal.addEventListener('abort', () => {
        const e = new Error('aborted');
        e.name = 'AbortError';
        reject(e);
      });
    });
  const ai = fakeAi({ 'gemini-flash-latest': hang, 'gemini-2.5-flash': '{"ok":3}' });
  assert.deepEqual(await askJson('hi', {}, ai.make), { ok: 3 });
  // The hung model waited its 12 s turn, then the next one answered.
  assert.deepEqual(ai.asked, DEFAULTS.slice(0, 2));
});

test('listed models are tried until one answers, which is remembered', async () => {
  // Like the real key: the newest listed model is busy.
  const list = [listed('gemini-3.8-flash'), listed('gemini-3.8-flash-lite')];
  const ai = fakeAi(
    { 'gemini-3.8-flash': googleError(503), 'gemini-3.8-flash-lite': '{"ok":5}' },
    list,
  );
  assert.deepEqual(await askJson('hi', {}, ai.make), { ok: 5 });
  assert.deepEqual(ai.asked, ['gemini-3.8-flash', 'gemini-3.8-flash-lite']);
  assert.equal(modelsToTry()[0], 'gemini-3.8-flash-lite');
});

test('a busy model gets one more try after a short pause', async () => {
  let calls = 0;
  const busyOnce = () => {
    calls++;
    if (calls === 1) throw googleError(503);
    return { text: '{"ok":6}' };
  };
  const ai = fakeAi({ 'gemini-3.8-flash': busyOnce }, [listed('gemini-3.8-flash')]);
  assert.deepEqual(await askJson('hi', {}, ai.make), { ok: 6 });
  assert.deepEqual(ai.asked, ['gemini-3.8-flash', 'gemini-3.8-flash']);
});
