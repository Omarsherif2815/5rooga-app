// Asks Gemini for JSON that follows `schema`. Used by the AI endpoints.
// Env vars: GEMINI_API_KEY (required), GEMINI_MODEL (optional; tried first).
//
// Speed: these are short JSON answers, so "thinking" is turned off (2.5
// models) or set to minimal (newer models). Thinking is what made answers
// slow enough to time out.
//
// Models: GEMINI_MODEL if set, then the model remembered from earlier, then
// DEFAULT_MODEL ("gemini-flash-latest", which Google keeps pointing at a
// current Flash model), then gemini-2.5-flash and gemini-2.5-flash-lite.
// Each model gets MODEL_TIMEOUT_MS and no hidden retries: when it is missing
// (404), busy (503 / 500), over its limit (429; free quotas are per model) or
// too slow, the next model is asked. When every one was missing, the server
// asks Google which models this key can use (models.list), picks one,
// remembers it while the server runs and tries once more.
import { GoogleGenAI } from '@google/genai';
import { HttpError } from './http.js';

// The app waits 30 s and Vercel allows 30 s (vercel.json), so the server
// gives up a little earlier and can still answer with a clear error.
const TIMEOUT_MS = 25000;
// One model's turn: short answers come back in a few seconds.
const MODEL_TIMEOUT_MS = 9000;
export const DEFAULT_MODEL = 'gemini-flash-latest';
const FALLBACK_MODELS = ['gemini-2.5-flash', 'gemini-2.5-flash-lite'];

// Google statuses that mean "ask another model": missing, over the limit,
// busy, or broken for now.
const TRY_NEXT = [404, 429, 500, 503];

// The model found with models.list, kept in memory while the server runs.
let pickedModel = null;

// Tests start each case with nothing remembered.
export function forgetPickedModel() {
  pickedModel = null;
}

// True when the key is there (used by /api/health; never shows the value).
export function geminiConfigured() {
  return Boolean(process.env.GEMINI_API_KEY);
}

// The models to try, in order (no repeats).
export function modelsToTry() {
  const models = [
    process.env.GEMINI_MODEL,
    pickedModel,
    DEFAULT_MODEL,
    ...FALLBACK_MODELS,
  ].filter(Boolean);
  return [...new Set(models)];
}

// The thinking settings to try for `model`, least thinking first. When the
// model refuses one (400), the next is tried; [] = nothing to set.
// - 2.0 / 1.5 models don't think.
// - 2.5 Flash and Flash-Lite: budget 0 turns thinking off (2.5 Pro can't).
// - Newer models (3.x, the "latest" aliases): MINIMAL, then LOW. Never
//   "nothing": without a setting they think at the default (high) level,
//   which is what made answers time out.
export function thinkingOptions(model) {
  if (/gemini-(1\.|2\.0)/.test(model)) return [];
  if (/gemini-2\.5/.test(model)) return /pro/.test(model) ? [] : [{ thinkingBudget: 0 }];
  if (/pro/.test(model)) return [{ thinkingLevel: 'LOW' }];
  return [{ thinkingLevel: 'MINIMAL' }, { thinkingLevel: 'LOW' }];
}

// The first (least) thinking setting for `model`, or undefined.
export function thinkingFor(model) {
  return thinkingOptions(model)[0];
}

// The version number in a name like "gemini-2.5-flash" (2.5); 0 when none.
function versionOf(name) {
  const match = name.match(/gemini-(\d+(\.\d+)?)/);
  return match ? Number(match[1]) : 0;
}

// The "flash" models that can generateContent from `models` (Google's list:
// { name: 'models/gemini-2.5-flash', supportedActions: [...] }), best first.
// Text-only: skips speech, image and live models. Stable models come before
// previews (they are faster and less limited); then the newest version; on a
// tie the shorter name wins (plain "flash" before "flash-lite").
// Names are without "models/".
export function rankFlash(models, skip = []) {
  const isPreview = (name) => /preview|exp/.test(name);
  const names = models
    .filter((m) => (m.supportedActions ?? []).includes('generateContent'))
    .map((m) => (m.name ?? '').replace(/^models\//, ''))
    .filter((name) => name.includes('flash'))
    .filter((name) => !/tts|image|live|audio/.test(name))
    .filter((name) => !skip.includes(name));
  names.sort(
    (a, b) =>
      isPreview(a) - isPreview(b) ||
      versionOf(b) - versionOf(a) ||
      a.length - b.length,
  );
  return names;
}

// The best flash model in `models`, or null when nothing fits.
export function pickNewestFlash(models, skip = []) {
  return rankFlash(models, skip)[0] ?? null;
}

// How many models from Google's list are tried when the usual ones fail.
const LISTED_TO_TRY = 4;

// Asks Google for the models this key can use; the best few (see rankFlash).
async function findModels(ai, skip) {
  const models = [];
  const pager = await ai.models.list();
  for await (const model of pager) models.push(model);
  return rankFlash(models, skip).slice(0, LISTED_TO_TRY);
}

// Asks one model with the least thinking it accepts: when Google refuses a
// thinking setting (400) the next one is tried; a 2.5 model that refuses
// budget 0 is asked once without a setting. `notes` collects what was refused.
async function ask(ai, model, prompt, schema, signal, notes = []) {
  const config = {
    responseMimeType: 'application/json',
    responseSchema: schema,
    temperature: 0,
    abortSignal: signal,
    // No hidden retries: a busy model gives its turn to the next one.
    httpOptions: { retryOptions: { attempts: 1 } },
  };
  const options = thinkingOptions(model);
  if (!options.length) return ai.models.generateContent({ model, contents: prompt, config });
  // 2.5 models may still answer without a setting; newer ones would think too long.
  const last = /gemini-2\.5/.test(model) ? [undefined] : [];
  let error;
  for (const thinking of [...options, ...last]) {
    try {
      return await ai.models.generateContent({
        model,
        contents: prompt,
        config: thinking ? { ...config, thinkingConfig: thinking } : config,
      });
    } catch (e) {
      if (e?.status !== 400) throw e;
      const name = thinking ? Object.values(thinking)[0] : 'none';
      console.error('Gemini refused thinking', name, 'for', model, e?.message);
      notes.push(`${model} refused thinking ${name}`);
      error = e;
    }
  }
  throw error;
}

// Tries each model in order, each with its own time limit inside the
// overall `signal`. Returns { response } or { error } (the last Google error;
// a slow model counts as status 'timeout'). Moves on when a model is missing,
// busy, over its limit or too slow; stops on other errors (e.g. a bad key).
async function tryModels(ai, models, prompt, schema, signal, attempts = []) {
  let error;
  for (const model of models) {
    if (signal.aborted) break;
    const turn = AbortSignal.any([signal, AbortSignal.timeout(MODEL_TIMEOUT_MS)]);
    const started = Date.now();
    try {
      const response = await ask(ai, model, prompt, schema, turn, attempts);
      console.log('Gemini answered with', model, 'in', Date.now() - started, 'ms');
      response.model = model;
      return { response };
    } catch (e) {
      const slow = e?.name === 'TimeoutError' || e?.name === 'AbortError';
      if (slow && signal.aborted) break;
      console.error('Gemini error', model, slow ? 'timeout' : e?.status, e?.message);
      error = slow ? { status: 'timeout' } : e;
      attempts.push(`${model} ${slow ? 'slow' : (e?.status ?? '?')}`);
      if (!slow && !TRY_NEXT.includes(e?.status)) break;
    }
  }
  if (signal.aborted) {
    throw new HttpError(504, 'AI_TIMEOUT', `The AI took too long to answer.${tried(attempts)}`);
  }
  return { error };
}

// " Tried: gemini-flash-latest 503, gemini-2.5-flash 404." for error
// messages, so the app (and the Vercel log) show what Google said. Model
// names and status codes only, nothing secret.
function tried(attempts) {
  return attempts.length ? ` Tried: ${attempts.join(', ')}.` : '';
}

// Sends `prompt` and returns the parsed JSON answer.
// Throws 503 without a key, 504 on timeout, 502 AI_NO_MODEL when no model is
// found (404, even after models.list), 502 AI_FAILED for other Google errors
// or an unusable answer. `makeAi` builds the Google client (tests pass a fake).
export async function askJson(prompt, schema, makeAi = (apiKey) => new GoogleGenAI({ apiKey })) {
  if (!geminiConfigured()) {
    throw new HttpError(503, 'AI_NOT_SET_UP', "AI suggestions aren't set up yet.");
  }
  const ai = makeAi(process.env.GEMINI_API_KEY);
  const signal = AbortSignal.timeout(TIMEOUT_MS);
  const models = modelsToTry();
  const attempts = [];
  let { response, error } = await tryModels(ai, models, prompt, schema, signal, attempts);

  // None of them could answer (missing, busy or slow): ask Google which other
  // models this key can use and try the best few; remember the one that
  // answers.
  if (!response && TRY_NEXT.concat('timeout').includes(error?.status)) {
    let found = [];
    try {
      found = await findModels(ai, models);
    } catch (e) {
      console.error('Gemini models.list error', e?.status, e?.message);
    }
    if (found.length) {
      console.log('Gemini listed models', found.join(', '));
      ({ response, error } = await tryModels(ai, found, prompt, schema, signal, attempts));
      if (response) pickedModel = response.model;
    }
  }

  // Everything was busy (503): Google asks to try again shortly. One more
  // try of the first busy model after a short pause, if there is time.
  if (!response && error?.status === 503 && !signal.aborted) {
    const busy = attempts.find((a) => a.endsWith(' 503'))?.split(' ')[0];
    if (busy) {
      await new Promise((resolve) => setTimeout(resolve, 1500));
      ({ response, error } = await tryModels(ai, [busy], prompt, schema, signal, attempts));
      if (response) pickedModel = busy;
    }
  }

  if (!response) {
    if (error?.status === 429) {
      throw new HttpError(
        503,
        'AI_BUSY',
        `The AI is busy right now (Google's limit). Try again in a minute.${tried(attempts)}`,
      );
    }
    if (error?.status === 'timeout') {
      throw new HttpError(504, 'AI_TIMEOUT', `The AI took too long to answer.${tried(attempts)}`);
    }
    if (error?.status === 404) {
      throw new HttpError(
        502,
        'AI_NO_MODEL',
        `The AI model wasn't found (Google: 404). Set GEMINI_MODEL to a current model.${tried(attempts)}`,
      );
    }
    // A wrong key or another Google problem shows here with its status (e.g. 400).
    throw new HttpError(
      502,
      'AI_FAILED',
      `The AI couldn't answer (Google: ${error?.status ?? 'no answer'}).${tried(attempts)}`,
    );
  }
  try {
    return JSON.parse(response.text);
  } catch {
    throw new HttpError(502, 'AI_FAILED', "The AI's answer wasn't readable.");
  }
}
