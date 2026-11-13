// Small helpers shared by every POST endpoint.

// An error the client should see: HTTP status + a short code + a message.
// `extra` adds fields to the JSON answer (e.g. expectedAmount).
export class HttpError extends Error {
  constructor(status, code, message, extra = {}) {
    super(message);
    this.status = status;
    this.code = code;
    this.extra = extra;
  }
}

// Wraps an endpoint: POST only, parses the JSON body, and turns errors into
// { "error": "CODE", "message": "..." }. `fn(req, body)` returns the JSON to send.
export function handle(fn) {
  return async function handler(req, res) {
    if (req.method !== 'POST') {
      res.setHeader('Allow', 'POST');
      return res.status(405).json({ error: 'METHOD_NOT_ALLOWED', message: 'Use POST.' });
    }
    try {
      const body = readBody(req);
      const result = await fn(req, body);
      return res.status(200).json(result);
    } catch (e) {
      if (e instanceof HttpError) {
        return res.status(e.status).json({ error: e.code, message: e.message, ...e.extra });
      }
      console.error(e);
      return res.status(500).json({ error: 'INTERNAL', message: 'Something went wrong.' });
    }
  };
}

// Vercel already parses JSON bodies; a string body is parsed here.
function readBody(req) {
  const body = req.body;
  if (body == null || body === '') return {};
  if (typeof body === 'string') {
    try {
      return JSON.parse(body);
    } catch {
      throw new HttpError(400, 'BAD_JSON', 'The request body is not valid JSON.');
    }
  }
  if (typeof body !== 'object') {
    throw new HttpError(400, 'BAD_JSON', 'The request body must be a JSON object.');
  }
  return body;
}
