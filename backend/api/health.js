// GET /api/health: tells the app (and you) that the backend is up, and which
// keys are set. It only says true/false, never the values.
import { firebaseConfigured } from '../lib/firebaseAdmin.js';
import { geminiConfigured } from '../lib/gemini.js';

export default function handler(req, res) {
  res.status(200).json({
    ok: true,
    service: '5rooga-backend',
    time: new Date().toISOString(),
    firebase: firebaseConfigured(),
    gemini: geminiConfigured(),
  });
}
