import { test, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import {
  askJson,
  forgetPickedModel,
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

test('the first model that answers is used without listing models', async () => {
  const ai = fakeAi({ 'gemini-flash-latest': '{"ok":true}' });
  assert.deepEqual(await askJson('hi', {}, ai.make), { ok: true });
  assert.deepEqual(ai.asked, ['gemini-flash-latest']);
  assert.deepEqual(ai.configs[0].thinkingConfig, { thinkingLevel: 'MINIMAL' });
  assert.equal(ai.configs[0].responseMimeType, 'application/json');
  assert.equal(ai.calls.list, 0);
});

test('a model that refuses MINIMAL thinking is asked again with LOW', async () => {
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

test('a 404 on the alias falls back to gemini-2.5-flash with thinking off', async () => {
  const ai = fakeAi({ 'gemini-2.5-flash': '{"ok":2}' });
  assert.deepEqual(await askJson('hi', {}, ai.make), { ok: 2 });
  assert.deepEqual(ai.asked, DEFAULTS.slice(0, 2));
  assert.deepEqual(ai.configs[1].thinkingConfig, { thinkingBudget: 0 });
});

test('a 404 lists the models, retries once with the pick and remembers it', async () => {
  process.env.GEMINI_MODEL = 'old-model';
  const list = googleList.filter((m) => /preview/.test(m.name));
  const ai = fakeAi({ 'gemini-3-flash-preview': '{"n":3}' }, list);
  assert.deepEqual(await askJson('hi', {}, ai.make), { n: 3 });
  assert.deepEqual(ai.asked, ['old-model', ...DEFAULTS, 'gemini-3-flash-preview']);
  assert.equal(ai.calls.list, 1);

  // The next question uses the remembered model (GEMINI_MODEL still first).
  delete process.env.GEMINI_MODEL;
  assert.deepEqual(modelsToTry(), ['gemini-3-flash-preview', ...DEFAULTS]);
  assert.deepEqual(await askJson('again', {}, ai.make), { n: 3 });
  assert.equal(ai.calls.list, 1);
});

test('when no model is found the answer is 502 AI_NO_MODEL', async () => {
  const ai = fakeAi({}, googleList.filter((m) => /preview/.test(m.name)));
  await assert.rejects(askJson('hi', {}, ai.make), {
    status: 502,
    code: 'AI_NO_MODEL',
    message:
      "The AI model wasn't found (Google: 404). Set GEMINI_MODEL to a current model." +
      ' Tried: gemini-flash-latest 404, gemini-2.5-flash 404, gemini-2.5-flash-lite 404,' +
      ' gemini-3-flash-preview 404, gemini-3-flash-lite-preview 404.',
  });
  // The defaults, then the best models from Google's list.
  assert.deepEqual(ai.asked, [...DEFAULTS, 'gemini-3-flash-preview', 'gemini-3-flash-lite-preview']);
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
    message:
      "The AI couldn't answer (Google: 400). Tried: my-model refused thinking MINIMAL, " +
      'my-model refused thinking LOW, my-model 400.',
  });
  // Asked with MINIMAL, then LOW thinking, then it stops.
  assert.deepEqual(ai.asked, ['my-model', 'my-model']);
  assert.equal(ai.calls.list, 0);
});

test('when every model is too slow the answer is 504 AI_TIMEOUT', async () => {
  const timeout = new Error('slow');
  timeout.name = 'TimeoutError';
  const ai = fakeAi(Object.fromEntries(DEFAULTS.map((m) => [m, timeout])));
  await assert.rejects(askJson('hi', {}, ai.make), { status: 504, code: 'AI_TIMEOUT' });
});

test('a busy or over-limit model gives its turn to the next one', async () => {
  const ai = fakeAi({
    'gemini-flash-latest': googleError(429),
    'gemini-2.5-flash': googleError(503),
    'gemini-2.5-flash-lite': '{"lite":true}',
  });
  assert.deepEqual(await askJson('hi', {}, ai.make), { lite: true });
  assert.deepEqual(ai.asked, DEFAULTS);
  // No hidden retries inside the library.
  assert.deepEqual(ai.configs[0].httpOptions, { retryOptions: { attempts: 1 } });
});

test('every model over its limit is 503 AI_BUSY', async () => {
  const ai = fakeAi({
    'gemini-flash-latest': googleError(429),
    'gemini-2.5-flash': googleError(429),
    'gemini-2.5-flash-lite': googleError(429),
  });
  await assert.rejects(askJson('hi', {}, ai.make), {
    status: 503,
    code: 'AI_BUSY',
    message:
      "The AI is busy right now (Google's limit). Try again in a minute. Tried: " +
      'gemini-flash-latest 429, gemini-2.5-flash 429, gemini-2.5-flash-lite 429.',
  });
  // It also looked for another model (the fake list is empty).
  assert.equal(ai.calls.list, 1);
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
  // The hung model waited its 8 s turn, then the next one answered.
  assert.deepEqual(ai.asked, DEFAULTS.slice(0, 2));
});

test('busy models make the server try another model from the list', async () => {
  const ai = fakeAi(
    {
      'gemini-flash-latest': googleError(503),
      'gemini-2.5-flash': googleError(503),
      'gemini-2.5-flash-lite': googleError(503),
      'gemini-2.0-flash': '{"ok":4}',
    },
    googleList,
  );
  assert.deepEqual(await askJson('hi', {}, ai.make), { ok: 4 });
  assert.deepEqual(ai.asked, [...DEFAULTS, 'gemini-2.0-flash']);
  // Remembered for the next question.
  assert.equal(modelsToTry()[0], 'gemini-2.0-flash');
});

test('several listed models are tried until one answers', async () => {
  // Like the real key: the usual names are gone, the newest listed one is busy.
  const list = [listed('gemini-3.8-flash'), listed('gemini-3.8-flash-lite')];
  const ai = fakeAi(
    { 'gemini-3.8-flash': googleError(503), 'gemini-3.8-flash-lite': '{"ok":5}' },
    list,
  );
  assert.deepEqual(await askJson('hi', {}, ai.make), { ok: 5 });
  assert.deepEqual(ai.asked, [...DEFAULTS, 'gemini-3.8-flash', 'gemini-3.8-flash-lite']);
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
  assert.deepEqual(ai.asked, [...DEFAULTS, 'gemini-3.8-flash', 'gemini-3.8-flash']);
});
