// Firebase Admin, set up once from the Vercel env vars.
// FIREBASE_SERVICE_ACCOUNT is the whole service account JSON on one line;
// DATABASE_URL is the Realtime Database URL.
import { initializeApp, getApps, cert } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getDatabase } from 'firebase-admin/database';
import { getMessaging } from 'firebase-admin/messaging';
import { HttpError } from './http.js';

// Reads the service account key the way it is usually pasted into Vercel:
// as the JSON file (one line or many), wrapped in quotes by mistake, or
// with real line breaks inside "private_key" instead of \n. Returns null
// when it still isn't a key.
export function parseServiceAccount(raw) {
  if (!raw) return null;
  let text = raw.trim();
  if ((text.startsWith("'") && text.endsWith("'")) || (text.startsWith('"') && text.endsWith('"'))) {
    text = text.slice(1, -1);
  }
  const attempts = [
    text,
    // Line breaks pasted inside the strings: make them \n again.
    text.replace(/\r?\n/g, '\\n'),
    // Escaped quotes, e.g. {\"type\": ...}.
    text.replace(/\\"/g, '"'),
  ];
  for (const attempt of attempts) {
    try {
      const account = JSON.parse(attempt);
      if (account && account.private_key && account.client_email) {
        // A doubly escaped key has "\\n" left in it: make those real breaks.
        account.private_key = account.private_key.replace(/\\n/g, '\n');
        return account;
      }
    } catch {
      // try the next form
    }
  }
  return null;
}

// True when both env vars are there and the key can be read (used by
// /api/health; never shows values).
export function firebaseConfigured() {
  return Boolean(
    process.env.DATABASE_URL && parseServiceAccount(process.env.FIREBASE_SERVICE_ACCOUNT),
  );
}

// The admin app. Without the env vars it throws a 503 instead of crashing.
function app() {
  if (getApps().length > 0) return getApps()[0];
  if (!process.env.FIREBASE_SERVICE_ACCOUNT || !process.env.DATABASE_URL) {
    throw new HttpError(503, 'NOT_SET_UP', "The server isn't connected to Firebase yet.");
  }
  const account = parseServiceAccount(process.env.FIREBASE_SERVICE_ACCOUNT);
  if (!account) {
    throw new HttpError(
      503,
      'NOT_SET_UP',
      'The server key (FIREBASE_SERVICE_ACCOUNT in Vercel) is not valid. Paste the whole service account JSON file again.',
    );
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
