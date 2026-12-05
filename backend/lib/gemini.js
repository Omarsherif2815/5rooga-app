// Asks Gemini for JSON that follows `schema`. Used by the AI endpoints.
// Env vars: GEMINI_API_KEY (required), GEMINI_MODEL (optional; tried first).
//
// Speed: these are short JSON answers, so "thinking" is turned off (2.5
// models) or set to minimal (newer models). Thinking is what made answers
// slow enough to time out.
//
// Models, in order: GEMINI_MODEL if set, then the model that answered last
// time. If neither answers, the server asks Google which models this key can
// use (models.list, once) and tries the best flash models from that list; if
// the list can't be read, DEFAULT_MODEL, gemini-2.5-flash and -lite.
// Each model gets MODEL_TIMEOUT_MS and no hidden retries: when it is missing
// (404), busy (503 / 500), over its limit (429; free quotas are per model) or
// too slow, the next model is asked.
//
// The server remembers while it runs: models that were missing (never asked
// again), models over their limit (rest for a minute), thinking settings a
// model refused, and the model that answered last.
import { GoogleGenAI } from '@google/genai';
import { HttpError } from './http.js';

// The app waits 30 s and Vercel allows 30 s (vercel.json), so the server
// gives up a little earlier and can still answer with a clear error.
const TIMEOUT_MS = 25000;
// One model's turn: short answers usually come back in a few seconds, but a
// crowded model can need longer.
const MODEL_TIMEOUT_MS = 12000;
// How long a model over its limit (429) is left alone.
const REST_MS = 60000;
export const DEFAULT_MODEL = 'gemini-flash-latest';
const FALLBACK_MODELS = ['gemini-2.5-flash', 'gemini-2.5-flash-lite'];

// Google statuses that mean "ask another model": missing, over the limit,
// busy, or broken for now.
const TRY_NEXT = [404, 429, 500, 503];

// What the server remembers while it runs (see the top of the file).
let pickedModel = null; // the model that answered last
let listedModels = null; // Google's list, best first; null = not read yet
const missing = new Set(); // models that answered 404
const resting = new Map(); // model -> time it may be asked again
const refused = new Map(); // model -> how many thinking settings it refused

// Tests start each case with nothing remembered.
export function forgetModels() {
  pickedModel = null;
  listedModels = null;
  missing.clear();
  resting.clear();
  refused.clear();
}

// False for a model that was missing or is resting after its limit.
function usable(model) {
  return !missing.has(model) && !((resting.get(model) ?? 0) > Date.now());
}

// True when the key is there (used by /api/health; never shows the value).
export function geminiConfigured() {
  return Boolean(process.env.GEMINI_API_KEY);
}

// The models to try, in order (no repeats, none missing or resting).
export function modelsToTry() {
  const models = [
    process.env.GEMINI_MODEL,
    pickedModel,
    ...(listedModels ?? [DEFAULT_MODEL, ...FALLBACK_MODELS]),
  ].filter(Boolean);
  return [...new Set(models)].filter(usable);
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

// Asks Google for the models this key can use: the flash models, best first
// (see rankFlash), or null when the list is empty or can't be read.
async function listModels(ai) {
  try {
    const models = [];
    const pager = await ai.models.list();
    for await (const model of pager) models.push(model);
    const ranked = rankFlash(models);
    console.log('Gemini listed models', ranked.join(', '));
    return ranked.length ? ranked : null;
  } catch (e) {
    console.error('Gemini models.list error', e?.status, e?.message);
    return null;
  }
}

// Asks one model with the least thinking it accepts: when Google refuses a
// thinking setting (400) the next one is tried, and the model starts there
// next time; a 2.5 model that refuses budget 0 is asked once without a
// setting. `notes` collects what was refused (for the log).
async function ask(ai, model, prompt, schema, signal, notes) {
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
  const settings = [...options, ...(/gemini-2\.5/.test(model) ? [undefined] : [])];
  const first = Math.min(refused.get(model) ?? 0, settings.length - 1);
  let error;
  for (let i = first; i < settings.length; i++) {
    const thinking = settings[i];
    try {
      return await ai.models.generateContent({
        model,
        contents: prompt,
        config: thinking ? { ...config, thinkingConfig: thinking } : config,
      });
    } catch (e) {
      if (e?.status !== 400) throw e;
      const name = thinking ? Object.values(thinking)[0] : 'none';
      notes.push(`${model} refused thinking ${name}`);
      refused.set(model, i + 1);
      error = e;
    }
  }
  throw error;
}

// Tries each model in order, each with its own time limit inside the
// overall `signal`. Returns { response } or { error } (the last Google error;
// a slow model counts as status 'timeout'; no error when no model was asked).
// Moves on when a model is missing, busy, over its limit or too slow; stops
// on other errors (e.g. a bad key). Remembers what happened (see the top).
async function tryModels(ai, models, prompt, schema, signal, attempts) {
  let error;
  for (const model of models) {
    if (signal.aborted) break;
    const turn = AbortSignal.any([signal, AbortSignal.timeout(MODEL_TIMEOUT_MS)]);
    const started = Date.now();
    try {
      const response = await ask(ai, model, prompt, schema, turn, attempts);
      console.log('Gemini answered with', model, 'in', Date.now() - started, 'ms');
      pickedModel = model;
      return { response };
    } catch (e) {
      const slow = e?.name === 'TimeoutError' || e?.name === 'AbortError';
      if (slow && signal.aborted) break;
      error = slow ? { status: 'timeout' } : e;
      attempts.push(`${model} ${slow ? 'slow' : (e?.status ?? '?')}`);
      if (e?.status === 404) missing.add(model);
      if (e?.status === 429) resting.set(model, Date.now() + REST_MS);
      if (!slow && !TRY_NEXT.includes(e?.status)) break;
    }
  }
  if (signal.aborted) {
    console.error('Gemini gave up after 25 s. Tried:', attempts.join(', '));
    throw new HttpError(504, 'AI_TIMEOUT', 'The AI took too long to answer.');
  }
  return { error };
}

// Sends `prompt` and returns the parsed JSON answer.
// Throws 503 AI_NOT_SET_UP without a key, 503 AI_BUSY when the models are
// busy or over their limit, 504 AI_TIMEOUT when they are too slow, 502
// AI_NO_MODEL when no model is found, 502 AI_FAILED for other Google errors
// or an unusable answer. The messages are plain; the details (which models
// were tried and what Google said) go to the Vercel log.
// `makeAi` builds the Google client (tests pass a fake).
export async function askJson(prompt, schema, makeAi = (apiKey) => new GoogleGenAI({ apiKey })) {
  if (!geminiConfigured()) {
    throw new HttpError(503, 'AI_NOT_SET_UP', "AI suggestions aren't set up yet.");
  }
  const ai = makeAi(process.env.GEMINI_API_KEY);
  const signal = AbortSignal.timeout(TIMEOUT_MS);
  const attempts = [];
  const asked = new Set();
  let response;
  let error;
  // Tries the models not asked yet in this request; keeps the last error.
  const run = async (models) => {
    const fresh = models.filter((m) => !asked.has(m) && usable(m));
    fresh.forEach((m) => asked.add(m));
    const result = await tryModels(ai, fresh, prompt, schema, signal, attempts);
    response = result.response;
    error = result.error ?? error;
  };

  // The model set by hand, then the one that answered last time.
  await run([process.env.GEMINI_MODEL, pickedModel].filter(Boolean));

  // Not answered (or nothing to ask yet): read Google's list once, then try
  // its best models (or the fixed names when the list can't be read).
  if (!response && (!error || TRY_NEXT.concat('timeout').includes(error.status))) {
    listedModels ??= await listModels(ai);
    await run(modelsToTry());
  }

  // Everything was busy (503): Google asks to try again shortly. One more
  // try of the first busy model after a short pause, if there is time.
  if (!response && error?.status === 503 && !signal.aborted) {
    const busy = attempts.find((a) => a.endsWith(' 503'))?.split(' ')[0];
    if (busy) {
      await new Promise((resolve) => setTimeout(resolve, 1500));
      ({ response, error } = await tryModels(ai, [busy], prompt, schema, signal, attempts));
    }
  }

  if (!response) {
    console.error('Gemini gave up. Tried:', attempts.join(', ') || 'nothing (all resting)');
    // Over the limit, busy, or every model still resting.
    if ([429, 500, 503].includes(error?.status) || (!error && resting.size)) {
      throw new HttpError(503, 'AI_BUSY', 'The AI is busy right now. Try again in a minute.');
    }
    if (error?.status === 'timeout') {
      throw new HttpError(504, 'AI_TIMEOUT', 'The AI took too long to answer.');
    }
    if (error?.status === 404 || !error) {
      throw new HttpError(502, 'AI_NO_MODEL', 'No AI model is available for this server.');
    }
    // A wrong key or another Google problem (e.g. 400); the log has the status.
    throw new HttpError(502, 'AI_FAILED', "The AI couldn't answer right now.");
  }
  try {
    return JSON.parse(response.text);
  } catch {
    throw new HttpError(502, 'AI_FAILED', "The AI's answer wasn't readable.");
  }
}
