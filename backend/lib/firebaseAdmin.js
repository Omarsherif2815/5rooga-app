// Firebase Admin, set up once from the Vercel env vars.
// FIREBASE_SERVICE_ACCOUNT is the whole service account JSON on one line;
// DATABASE_URL is the Realtime Database URL.
import { initializeApp, getApps, cert } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getDatabase } from 'firebase-admin/database';
import { getMessaging } from 'firebase-admin/messaging';
import { HttpError } from './http.js';

// True when both env vars are there (used by /api/health; never shows values).
export function firebaseConfigured() {
  return Boolean(process.env.FIREBASE_SERVICE_ACCOUNT && process.env.DATABASE_URL);
}

// The admin app. Without the env vars it throws a 503 instead of crashing.
function app() {
  if (getApps().length > 0) return getApps()[0];
  if (!firebaseConfigured()) {
    throw new HttpError(503, 'NOT_SET_UP', "The server isn't connected to Firebase yet.");
  }
  let account;
  try {
    account = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT);
  } catch {
    throw new HttpError(503, 'NOT_SET_UP', 'FIREBASE_SERVICE_ACCOUNT is not valid JSON.');
  }
  return initializeApp({ credential: cert(account), databaseURL: process.env.DATABASE_URL });
}

// The Realtime Database (admin access, rules don't apply).
export function db() {
  return getDatabase(app());
}

// Firebase Cloud Messaging, for push notifications (phase 5).
export function messaging() {
  return getMessaging(app());
}

// Reads "Authorization: Bearer <idToken>" and returns the caller's uid, or throws 401.
export async function requireUser(req) {
  const header = req.headers?.authorization ?? '';
  const match = /^Bearer (.+)$/.exec(header);
  if (!match) throw new HttpError(401, 'NO_TOKEN', 'Please sign in again.');
  const auth = getAuth(app());
  try {
    const decoded = await auth.verifyIdToken(match[1]);
    return decoded.uid;
  } catch {
    throw new HttpError(401, 'BAD_TOKEN', 'Please sign in again.');
  }
}
