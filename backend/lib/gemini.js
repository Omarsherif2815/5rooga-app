// Asks Gemini for JSON that follows `schema`. Used by the AI endpoints.
// Env vars: GEMINI_API_KEY (required), GEMINI_MODEL (optional).
import { GoogleGenAI } from '@google/genai';
import { HttpError } from './http.js';

const TIMEOUT_MS = 8000;

// True when the key is there (used by /api/health; never shows the value).
export function geminiConfigured() {
  return Boolean(process.env.GEMINI_API_KEY);
}

// Sends `prompt` and returns the parsed JSON answer.
// Throws 503 without a key, 504 on timeout, 502 when the answer is unusable.
export async function askJson(prompt, schema) {
  if (!geminiConfigured()) {
    throw new HttpError(503, 'AI_NOT_SET_UP', "AI suggestions aren't set up yet.");
  }
  const ai = new GoogleGenAI({ apiKey: process.env.GEMINI_API_KEY });
  let response;
  try {
    response = await ai.models.generateContent({
      model: process.env.GEMINI_MODEL || 'gemini-2.5-flash',
      contents: prompt,
      config: {
        responseMimeType: 'application/json',
        responseSchema: schema,
        temperature: 0,
        abortSignal: AbortSignal.timeout(TIMEOUT_MS),
      },
    });
  } catch (e) {
    if (e?.name === 'TimeoutError' || e?.name === 'AbortError') {
      throw new HttpError(504, 'AI_TIMEOUT', 'The AI took too long to answer.');
    }
    console.error(e);
    throw new HttpError(502, 'AI_FAILED', "The AI couldn't answer.");
  }
  try {
    return JSON.parse(response.text);
  } catch {
    throw new HttpError(502, 'AI_FAILED', "The AI's answer wasn't readable.");
  }
}
