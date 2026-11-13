// Asks Gemini for JSON that follows `schema`. Used by the AI endpoints.
// Env vars: GEMINI_API_KEY (required), GEMINI_MODEL (optional; tried first).
// Without GEMINI_MODEL, or when Google says a model doesn't exist (404), the
// next model in FALLBACK_MODELS is tried.
import { GoogleGenAI } from '@google/genai';
import { HttpError } from './http.js';

// The app waits 20 s, so the server gives up a little earlier.
const TIMEOUT_MS = 15000;
export const FALLBACK_MODELS = ['gemini-2.5-flash', 'gemini-2.0-flash'];

// True when the key is there (used by /api/health; never shows the value).
export function geminiConfigured() {
  return Boolean(process.env.GEMINI_API_KEY);
}

// The models to try, in order: GEMINI_MODEL (if set), then the fallbacks.
export function modelsToTry() {
  const chosen = process.env.GEMINI_MODEL;
  const models = chosen ? [chosen, ...FALLBACK_MODELS] : [...FALLBACK_MODELS];
  return [...new Set(models)];
}

// Sends `prompt` and returns the parsed JSON answer.
// Throws 503 without a key, 504 on timeout, 502 AI_NO_MODEL when every model
// is missing (404), 502 AI_FAILED for other Google errors or an unusable answer.
// `makeAi` builds the Google client (tests pass a fake one).
export async function askJson(prompt, schema, makeAi = (apiKey) => new GoogleGenAI({ apiKey })) {
  if (!geminiConfigured()) {
    throw new HttpError(503, 'AI_NOT_SET_UP', "AI suggestions aren't set up yet.");
  }
  const ai = makeAi(process.env.GEMINI_API_KEY);
  const signal = AbortSignal.timeout(TIMEOUT_MS);
  let response;
  let lastError;
  for (const model of modelsToTry()) {
    try {
      response = await ai.models.generateContent({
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
      break;
    } catch (e) {
      if (e?.name === 'TimeoutError' || e?.name === 'AbortError') {
        throw new HttpError(504, 'AI_TIMEOUT', 'The AI took too long to answer.');
      }
      console.error('Gemini error', model, e?.status, e?.message);
      lastError = e;
      // 404 = this model doesn't exist for this key: try the next one.
      if (e?.status !== 404) break;
    }
  }
  if (!response) {
    // Every model answered 404: none of them is available to this key.
    if (lastError?.status === 404) {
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
      `The AI couldn't answer (Google: ${lastError?.status ?? 'no answer'}).`,
    );
  }
  try {
    return JSON.parse(response.text);
  } catch {
    throw new HttpError(502, 'AI_FAILED', "The AI's answer wasn't readable.");
  }
}
