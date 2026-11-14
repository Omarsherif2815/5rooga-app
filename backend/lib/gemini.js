// Asks Gemini for JSON that follows `schema`. Used by the AI endpoints.
// Env vars: GEMINI_API_KEY (required), GEMINI_MODEL (optional; tried first).
// Without GEMINI_MODEL the server starts with DEFAULT_MODEL. When Google says a
// model doesn't exist (404), the server asks Google which models this key can
// use (models.list), picks the newest "flash" one, remembers it while the
// server runs and tries once more.
import { GoogleGenAI } from '@google/genai';
import { HttpError } from './http.js';

// The app waits 20 s, so the server gives up a little earlier.
const TIMEOUT_MS = 15000;
export const DEFAULT_MODEL = 'gemini-2.5-flash';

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

// The models to try first, in order: GEMINI_MODEL (if set), then the
// remembered model (or DEFAULT_MODEL when none is remembered yet).
export function modelsToTry() {
  const models = [pickedModel ?? DEFAULT_MODEL];
  if (process.env.GEMINI_MODEL) models.unshift(process.env.GEMINI_MODEL);
  return [...new Set(models)];
}

// The version number in a name like "gemini-2.5-flash" (2.5); 0 when none.
function versionOf(name) {
  const match = name.match(/gemini-(\d+(\.\d+)?)/);
  return match ? Number(match[1]) : 0;
}

// Picks the newest "flash" model that can generateContent from `models`
// (Google's list: { name: 'models/gemini-2.5-flash', supportedActions: [...] }).
// Text-only: skips speech, image and live models. Newest = highest version;
// on a tie the shorter name wins (plain "flash" before "flash-lite-preview").
// Returns the name without "models/", or null when nothing fits.
export function pickNewestFlash(models, skip = []) {
  const names = models
    .filter((m) => (m.supportedActions ?? []).includes('generateContent'))
    .map((m) => (m.name ?? '').replace(/^models\//, ''))
    .filter((name) => name.includes('flash'))
    .filter((name) => !/tts|image|live|audio/.test(name))
    .filter((name) => !skip.includes(name));
  names.sort((a, b) => versionOf(b) - versionOf(a) || a.length - b.length);
  return names[0] ?? null;
}

// Asks Google for the models this key can use and picks one (see above).
async function findModel(ai, skip) {
  const models = [];
  const pager = await ai.models.list();
  for await (const model of pager) models.push(model);
  return pickNewestFlash(models, skip);
}

// Tries each model in order. Returns { response } or { error } (the last
// Google error). Moves on to the next model only on a 404.
async function tryModels(ai, models, prompt, schema, signal) {
  let error;
  for (const model of models) {
    try {
      const response = await ai.models.generateContent({
        model,
        contents: prompt,
        config: {
          responseMimeType: 'application/json',
          responseSchema: schema,
          temperature: 0,
          abortSignal: signal,
        },
      });
      console.log('Gemini answered with', model);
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
