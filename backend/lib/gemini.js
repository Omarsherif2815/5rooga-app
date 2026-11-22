// Asks Gemini for JSON that follows `schema`. Used by the AI endpoints.
// Env vars: GEMINI_API_KEY (required), GEMINI_MODEL (optional; tried first).
//
// Speed: these are short JSON answers, so "thinking" is turned off (2.5
// models) or set to minimal (newer models). Thinking is what made answers
// slow enough to time out.
//
// Models: GEMINI_MODEL if set, then the model remembered from earlier, then
// DEFAULT_MODEL ("gemini-flash-latest", which Google keeps pointing at a
// current Flash model), then gemini-2.5-flash. When Google says every one of
// them doesn't exist (404), the server asks Google which models this key can
// use (models.list), picks one, remembers it while the server runs and tries
// once more.
import { GoogleGenAI } from '@google/genai';
import { HttpError } from './http.js';

// The app waits 30 s and Vercel allows 30 s (vercel.json), so the server
// gives up a little earlier and can still answer with a clear error.
const TIMEOUT_MS = 25000;
export const DEFAULT_MODEL = 'gemini-flash-latest';
const FALLBACK_MODEL = 'gemini-2.5-flash';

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
    FALLBACK_MODEL,
  ].filter(Boolean);
  return [...new Set(models)];
}

// The thinking setting for `model`: as little thinking as the model allows.
// - 2.0 / 1.5 models don't think: nothing to set.
// - 2.5 Flash and Flash-Lite: budget 0 turns thinking off (2.5 Pro can't).
// - Newer models (3.x, the "latest" aliases): the lowest thinking level.
// Returns undefined when there is nothing to set.
export function thinkingFor(model) {
  if (/gemini-(1\.|2\.0)/.test(model)) return undefined;
  if (/gemini-2\.5/.test(model)) {
    return /pro/.test(model) ? undefined : { thinkingBudget: 0 };
  }
  return { thinkingLevel: /pro/.test(model) ? 'LOW' : 'MINIMAL' };
}

// The version number in a name like "gemini-2.5-flash" (2.5); 0 when none.
function versionOf(name) {
  const match = name.match(/gemini-(\d+(\.\d+)?)/);
  return match ? Number(match[1]) : 0;
}

// Picks a "flash" model that can generateContent from `models` (Google's
// list: { name: 'models/gemini-2.5-flash', supportedActions: [...] }).
// Text-only: skips speech, image and live models. Stable models come before
// previews (they are faster and less limited); then the newest version; on a
// tie the shorter name wins (plain "flash" before "flash-lite").
// Returns the name without "models/", or null when nothing fits.
export function pickNewestFlash(models, skip = []) {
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
  return names[0] ?? null;
}

// Asks Google for the models this key can use and picks one (see above).
async function findModel(ai, skip) {
  const models = [];
  const pager = await ai.models.list();
  for await (const model of pager) models.push(model);
  return pickNewestFlash(models, skip);
}

// Asks one model. If Google refuses the thinking setting (400), asks the same
// model once more without it.
async function ask(ai, model, prompt, schema, signal) {
  const config = {
    responseMimeType: 'application/json',
    responseSchema: schema,
    temperature: 0,
    abortSignal: signal,
  };
  const thinking = thinkingFor(model);
  if (!thinking) return ai.models.generateContent({ model, contents: prompt, config });
  try {
    return await ai.models.generateContent({
      model,
      contents: prompt,
      config: { ...config, thinkingConfig: thinking },
    });
  } catch (e) {
    if (e?.status !== 400) throw e;
    console.error('Gemini refused the thinking setting', model, e?.message);
    return ai.models.generateContent({ model, contents: prompt, config });
  }
}

// Tries each model in order. Returns { response } or { error } (the last
// Google error). Moves on to the next model only on a 404.
async function tryModels(ai, models, prompt, schema, signal) {
  let error;
  for (const model of models) {
    try {
      const started = Date.now();
      const response = await ask(ai, model, prompt, schema, signal);
      console.log('Gemini answered with', model, 'in', Date.now() - started, 'ms');
      return { response };
    } catch (e) {
      if (e?.name === 'TimeoutError' || e?.name === 'AbortError') {
        throw new HttpError(504, 'AI_TIMEOUT', 'The AI took too long to answer.');
      }
      console.error('Gemini error', model, e?.status, e?.message);
      error = e;
      // 404 = this model doesn't exist for this key: try the next one.
      if (e?.status !== 404) break;
    }
  }
  return { error };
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
  const tried = modelsToTry();
  let { response, error } = await tryModels(ai, tried, prompt, schema, signal);

  // Every model was missing: ask Google which one to use, remember it, retry once.
  if (!response && error?.status === 404) {
    let found = null;
    try {
      found = await findModel(ai, tried);
    } catch (e) {
      console.error('Gemini models.list error', e?.status, e?.message);
    }
    if (found) {
      console.log('Gemini picked model', found);
      pickedModel = found;
      ({ response, error } = await tryModels(ai, [found], prompt, schema, signal));
    }
  }

  if (!response) {
    if (error?.status === 404) {
      throw new HttpError(
        502,
        'AI_NO_MODEL',
        "The AI model wasn't found (Google: 404). Set GEMINI_MODEL to a current model.",
      );
    }
    // A wrong key or another Google problem shows here with its status (e.g. 400).
    throw new HttpError(
      502,
      'AI_FAILED',
      `The AI couldn't answer (Google: ${error?.status ?? 'no answer'}).`,
    );
  }
  try {
    return JSON.parse(response.text);
  } catch {
    throw new HttpError(502, 'AI_FAILED', "The AI's answer wasn't readable.");
  }
}
