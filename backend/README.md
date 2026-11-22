# 5rooga backend (Vercel)

Small serverless functions in `api/` for the parts the app must not do by itself: card payments
(Paymob, test mode) and points, the AI (Gemini), and notifications (inbox + push). Shared code is in `lib/`, tests in
`test/`. Dependencies: `firebase-admin` 13 and `@google/genai` (Node 22; `package.json` pins `22.x` so Vercel uses it).

**Card payments go through Paymob in TEST MODE** (sandbox: test cards, no real money). The app
never sees card details: it opens Paymob's checkout page, and Paymob's webhook tells the backend
the payment went through. Cash and InstaPay are confirmed by the venue in the app (no backend).
The old simulated `/api/payments/online` is switched off (410).

## Environment variables (Vercel only)

Secrets live only in Vercel → your project → Settings → Environment Variables. Never put them in
the app's `.env` or in this repo.

| Variable | What it is | Needed by |
|---|---|---|
| `FIREBASE_SERVICE_ACCOUNT` | The whole service account JSON on **one line** (Firebase console → Project settings → Service accounts → Generate new private key) | payments, AI, notify |
| `DATABASE_URL` | The Realtime Database URL (the same value as in the app's `.env`) | payments, AI, notify |
| `GEMINI_API_KEY` | A Gemini API key from Google AI Studio | the two AI endpoints |
| `PAYMOB_SECRET_KEY`, `PAYMOB_PUBLIC_KEY`, `PAYMOB_CARD_INTEGRATION_ID`, `PAYMOB_HMAC_SECRET` | Paymob **test** keys (see "Paymob (test mode)" below) | card payments |
| `GEMINI_MODEL` | Optional. Tried first; then `gemini-flash-latest`, then `gemini-2.5-flash`. Thinking is turned off (2.5) or set to minimal (newer models) so the short JSON answers come back fast. When Google answers 404 (model not found) the server asks Google which models the key can use (`models.list`), picks a "flash" model that supports `generateContent` (stable before preview, then newest), remembers it while it runs and retries once. The Vercel log says which model answered | the two AI endpoints |

A missing variable never crashes a function. `/api/health` still answers and shows `false` for the
missing part; the other endpoints answer **503** with a clear code (`NOT_SET_UP` for Firebase,
`AI_NOT_SET_UP` for Gemini), and the app turns that one feature off with a friendly message.

## Deploy (once)

1. Import the GitHub repo in Vercel and set **Root Directory** to `backend`.
2. Add the environment variables above, then deploy (redeploy after changing them).
3. Open `https://<your-project>.vercel.app/api/health`. It answers `"ok": true`, and `firebase` /
   `gemini` say which keys are set.
4. Put that base URL in the app's `.env` as `BACKEND_URL` and restart the app.

## Tests

```
npm install
npm test        # node --test: points, payments, outing flow, split rules, venue suggestions, notify
```

The tests use a fake database and a fake Gemini, so they need no keys and no network.

## How every endpoint works

- Every endpoint except health is **POST** with a JSON body. Another method → 405
  `METHOD_NOT_ALLOWED`.
- The caller sends their Firebase sign-in token: `Authorization: Bearer <idToken>`. The server
  checks it and gets the caller's uid. Nobody can act for someone else.
- Errors are always `{ "error": "CODE", "message": "Text the app can show" }`.

Errors every POST endpoint can give:

| Status | Code | When |
|---|---|---|
| 400 | `BAD_JSON` | the body is not a JSON object |
| 400 | `BAD_INPUT` | a field is missing or wrong |
| 401 | `NO_TOKEN` / `BAD_TOKEN` | no token, or an invalid or expired one ("Please sign in again.") |
| 503 | `NOT_SET_UP` | `FIREBASE_SERVICE_ACCOUNT` or `DATABASE_URL` is missing |
| 500 | `INTERNAL` | anything unexpected |

Money is always int **piastres** (1 EGP = 100 piastres), as in the app.

### `GET /api/health`

- **Who:** anyone, no token. The app doesn't need it; open it in a browser to check a deploy.
- **Answer 200:**
  ```json
  { "ok": true, "service": "5rooga-backend", "time": "2026-12-10T18:00:00.000Z",
    "firebase": true, "gemini": false }
  ```
  `firebase` and `gemini` only say whether the keys are set, never their values.
- **Env vars:** none.

### `POST /api/payments/online` (switched off)

Answers **410 `GONE`** since #19: it used to SIMULATE a payment. Its `payOnline()` is what the Paymob
webhook uses to record a card payment, so the checks and writes below are still what happens when
a card payment succeeds.

- **Who:** a member who is **going** on the outing (otherwise 403 `NOT_A_MEMBER`).
- **Body:**
  ```json
  { "outingId": "-Nx1", "kind": "share", "amount": 76000, "pointsUsed": 200 }
  { "outingId": "-Nx1", "kind": "deposit", "amount": 20000, "pointsUsed": 0 }
  ```
- **Checks:**
  - `share`: the outing is `billClosed`, you haven't paid yet, your share in the closed bill is more
    than 0, the closed bill's shares add up to "left to pay", points come in blocks of 100 and you
    have them, and `amount` = share − 10 EGP per 100 points.
  - `deposit`: the outing is at the `deposits` step, you haven't paid it yet, no points, and `amount`
    = what the venue's `paymentPolicy` asks before the booking (#28): the venue's deposit, or for
    `full` your whole pre-order share from `outings/{id}/prepay/{uid}` (frozen by the venue's app
    when it accepted; the shares must add up to the pre-order total with service and VAT, else
    409 `BAD_PREPAY`). Nothing for `none` ("Pay at the venue").
- **Writes** (one atomic update): `outings/{id}/paymentStatuses/{uid} = "paidOnline"` (share) or
  `outings/{id}/depositsPaid/{uid} = true` (deposit); the points history entries
  `pointsHistory/{uid}/{id}_{kind}` (and `..._discount` when points were used); and
  `loyalty/{uid}/points` (+ earned − used). Earned = 1 point per full 10 EGP paid.
- **Then:** if this was the last payment, the outing moves on: deposits → `confirmed` (deposits
  only open after the venue accepted the booking, so the last one books it), or `billClosed` →
  `settled`. A transaction makes sure only one payer moves it. The organizer is notified when it
  is settled; a failed notification never fails the payment.
- Nothing can be paid while the booking waits for the venue (`pendingVenue`) or was turned down
  (`rejected`): deposits need `deposits`, shares need `billClosed` (409 `WRONG_STATE`).
- **Answer 200:**
  ```json
  { "ok": true, "status": "paidOnline", "amount": 76000, "pointsUsed": 200,
    "pointsEarned": 76, "balance": 116, "outingStatus": "billClosed" }
  ```
- **Errors:**

  | Status | Code | When |
  |---|---|---|
  | 400 | `BAD_INPUT` | missing or wrong `outingId`, `kind` or `amount`, or a `pointsUsed` that is not a whole number ≥ 0 (a missing `pointsUsed` counts as 0) |
  | 400 | `BAD_POINTS` | points not in blocks of 100, or points on a deposit |
  | 403 | `NOT_A_MEMBER` | you're not going on this outing |
  | 404 | `NOT_FOUND` | the outing doesn't exist |
  | 409 | `WRONG_STATE` | the bill (or the deposits step) isn't open |
  | 409 | `ALREADY_PAID` | you already paid this |
  | 409 | `NOTHING_TO_PAY` | your share is 0, or nothing is due before the booking |
  | 409 | `BAD_PREPAY` | the frozen full-payment shares don't add up to the pre-order |
  | 409 | `NOT_ENOUGH_POINTS` | more points than you have or than the share allows |
  | 409 | `BAD_BILL` | the closed bill doesn't add up |
  | 422 | `AMOUNT_MISMATCH` | the amount is not what you owe; the answer adds `expectedAmount` |

- **Env vars:** `FIREBASE_SERVICE_ACCOUNT`, `DATABASE_URL`.

Cash is **not** a backend call: the member marks `cashPending` in the database and the venue manager
marks `paidCash` (the security rules allow exactly that).

### `POST /api/ai/split-rules`

Turns the organizer's sentence into "who pays 0" (exceptions). **Writes nothing**: the app shows a
preview and the organizer taps Apply.

- **Who:** the outing's **organizer** (otherwise 403 `NOT_ORGANIZER`).
- **Body:**
  ```json
  { "outingId": "-Nx1", "text": "It's Omar's birthday, he doesn't pay" }
  ```
  `text` is 1 to 300 characters.
- **What Gemini sees:** only the going members' ids and names (no prices, no emails). The answer
  schema only allows those ids, so the model can't invent people.
- **Checks on the answer:** a going member, not already paid, a reason of 1-30 characters, no
  duplicates, and at least one person still pays. Anything else, and anything that isn't "X pays 0"
  (for example "Sara covers Mariam"), goes to `ignored`.
- **Answer 200:**
  ```json
  { "exceptions": [ { "memberId": "uidOmar", "reason": "Birthday" } ],
    "note": "Omar pays 0 (Birthday).",
    "ignored": [ "Sara covers Mariam" ] }
  ```
- **Errors:** 403 `NOT_ORGANIZER`, 404 `NOT_FOUND`, 409 `TOO_FEW_PEOPLE` (fewer than two going),
  502 `AI_NO_MODEL` (Google answered 404, even for the model picked from `models.list`), 502 `AI_FAILED` (Gemini failed or gave
  an unreadable answer), 504 `AI_TIMEOUT` (more than 25 s; `vercel.json` gives the AI functions 30 s),
  503 `AI_NOT_SET_UP` (no `GEMINI_API_KEY`). The app says which cause happened (not set up,
  signed out, timeout, model not found, outing not found, server error, no connection); the
  manual list is always there.
- **Env vars:** `FIREBASE_SERVICE_ACCOUNT`, `DATABASE_URL`, `GEMINI_API_KEY` (optional
  `GEMINI_MODEL`).

### `POST /api/ai/venue-suggestions`

Picks up to 3 of **our** venues for what the group wants. **Writes nothing.**

- **Who:** any signed-in user.
- **Body:**
  ```json
  { "prompt": "Something active and cheap for 5 near Zamalek", "groupSize": 5,
    "near": { "lat": 30.06, "lng": 31.22 } }
  ```
  `prompt` is 1 to 300 characters; `groupSize` (1-50) and `near` are optional.
- **What Gemini sees:** a short list of at most 30 venues from the database: id, name, kind, area,
  average dish price and deposit in EGP, and the distance when `near` is given (closest first). No
  users, no outings. The answer schema only allows those venue ids.
- **Checks on the answer:** unknown ids and duplicates are dropped; at most 3 are kept. With no
  venues in the database the answer is an empty list (Gemini is not called).
- **Answer 200:**
  ```json
  { "suggestions": [ { "venueId": "smash-padel", "reason": "Active, 100 EGP deposit, in Zamalek" } ] }
  ```
- **Errors:** 502 `AI_NO_MODEL`, 502 `AI_FAILED`, 504 `AI_TIMEOUT`, 503 `AI_NOT_SET_UP`. The app says which cause
  happened, and "Pick places yourself" always works. The caller's `users/{uid}/favourites` (a
  list or `{kind: true}`, optional) is added to the prompt.
- **Env vars:** `FIREBASE_SERVICE_ACCOUNT`, `DATABASE_URL`, `GEMINI_API_KEY` (optional
  `GEMINI_MODEL`).

### `POST /api/notify`

Tells the right people that something happened in an outing: an Inbox entry for each of them, and a
push to their phones. The app calls it after its own database write worked, and never waits for it:
if it fails, the user's change is still saved.

- **Who:** depends on the event (table below). The server reads the live outing, checks the caller
  and works out the recipients itself. The only list it takes from the app is `to`, and only when
  everyone in it is a member of the outing. The caller never gets their own notification.
- **Body:**
  ```json
  { "event": "bookingAccepted", "outingId": "-Nx1" }
  { "event": "invited", "outingId": "-Nx1", "to": ["uidSara"] }
  ```
  `to` (1 to 50 uids) is needed only for `invited` and `cashConfirmed`.
- **Events:**

  | Event | Caller must be | Outing must be | Who gets it | Opens |
  |---|---|---|---|---|
  | `invited` | organizer | everyone in `to` is a member | `to` | `/outing` |
  | `placeChosen` | organizer | venue chosen | going members | `/outing` |
  | `bookingRequested` | a member | `pendingVenue` | venue manager | `/manage/booking` |
  | `bookingAccepted` | venue manager (organizer if no manager) | `deposits` or `confirmed` | going members | `/outing` |
  | `bookingRejected` | venue manager | `rejected` | going members (with the reason) | `/outing` |
  | `billClosed` | organizer | `billClosed` | members with something to pay, and the venue manager | `/bill` |
  | `cashPending` | a going member | their status is `cashPending` (or `instapayPending`), or their deposit is pending by InstaPay | venue manager | `/manage/booking` |
  | `cashConfirmed` | venue manager (organizer if no manager) | everyone in `to` is `paidCash` or `paidInstapay` (the text says cash or InstaPay) | `to` | `/bill` |
  | `settled` | venue manager (or the payments endpoint) | `settled` | organizer, and the venue manager when the payments endpoint sends it | `/bill` |
  | `memberDeclined` | the member who said no | they declined and the venue has the request (`pendingVenue`, `rejected`, `deposits`, `confirmed`) | venue manager | `/manage/booking` |
  | `cancelled` | organizer | `cancelled` (the app sends it only when the venue had the request) | going members and the venue manager | `/outing` |

  The venue manager's copy of an update that members get too always opens `/manage/booking`
  (and `billClosed` has its own text for them).

- **Writes:** `notifications/{uid}/{event}_{outingId}` for each recipient (`cashPending` and
  `memberDeclined` add `_{member uid}`) = `{ event, title, body, route, outingId, at }`. The id is fixed, so a retry
  overwrites instead of adding a copy. Then it pushes to every token in `users/{uid}/fcmTokens` and
  deletes tokens that FCM says are gone.
- **Answer 200:**
  ```json
  { "ok": true, "recipients": 3, "pushed": 2 }
  ```
  `pushed` counts phones that got the push (0 until the app has push set up).
- **Errors:** 400 `BAD_INPUT` (unknown event, bad id, or `to` missing), 403 `NOT_ALLOWED` (you
  can't send this event), 404 `NOT_FOUND`, 409 `WRONG_STATE` (the outing doesn't match the event).
- **Env vars:** `FIREBASE_SERVICE_ACCOUNT`, `DATABASE_URL` (push uses the same service account).
- **Logs:** each recipient with no saved phone, and each failed push (with FCM's error code), is
  logged in Vercel's logs. A failing push never undoes the inbox entry.

### `POST /api/notify/test`

Pushes "Test notification" to the caller's own phones (every token in `users/{caller}/fcmTokens`),
to check push end to end without an outing. Writes no inbox entry. Kept for debugging; the app
has no button for it any more (#32).

- **Who:** any signed-in user (401 `NO_TOKEN`/`BAD_TOKEN` otherwise). **Body:** `{}`.
- **Answer 200:** `{ "ok": true, "tried": 1, "succeeded": 1 }`. `tried` 0 means this user has no
  saved phone token yet; dead tokens are deleted as for `/api/notify`.

### `POST /api/friends/request` and `POST /api/friends/accept`

Friend requests by username (`lib/friends.js`). Both write someone else's data, so they run here.

- **request** `{ "toUid": "uidSara" }`: writes `friendRequests/{toUid}/{caller}` =
  `{ name, username, at }`, then the inbox entry `notifications/{toUid}/friendRequest_{caller}`
  ("Youssef sent you a friend request.") and a push. 400 for yourself, 404 `NOT_FOUND` when there is
  no such user or they blocked you, 409 `ALREADY_FRIENDS`, 409 `NO_USERNAME`.
- **accept** `{ "fromUid": "uidSara" }`: checks `friendRequests/{caller}/{fromUid}` exists (else
  404), then in one update writes `users/{caller}/friends/{fromUid}` and
  `users/{fromUid}/friends/{caller}` (`{ name }`, first names) and removes the request. The sender
  gets `friendAccepted_{caller}` and a push.
- **Answer 200:** `{ "ok": true, "pushed": 1 }`. Declining or cancelling is done by the app: it
  deletes the request (the rules allow both people to).
- Both notifications have the route `/friends`, so tapping them opens Friends (Accept / Decline).

### `POST /api/friends/remove`

Ends a friendship, or blocks someone (`lib/friends.js`).

- **Request** `{ "uid": "uidSara", "block": false }`: removes `users/{caller}/friends/{uid}` and
  `users/{uid}/friends/{caller}` in one update. With `"block": true` it also writes
  `users/{caller}/blocked/{uid}` (`{ name }`) and drops any friend request between them. A blocked
  person can't find you by username or send you requests. Unblocking is done by the app: it deletes
  `users/{caller}/blocked/{uid}` (your own data).
- **Answer 200:** `{ "ok": true }`. 400 for yourself or a bad id.


## Paymob (test mode)

Card payments (Visa / Mastercard) go through Paymob's **sandbox**: no real money moves. Code in
`lib/paymob.js` and `api/payments/paymob/`.

### `POST /api/payments/paymob/start`

Signed-in member (`Authorization: Bearer <idToken>`). Same checks as `/api/payments/online` above.
Creates a Paymob intention (`POST https://accept.paymob.com/v1/intention/`, header
`Authorization: Token <PAYMOB_SECRET_KEY>`) with `amount` (piastres = Paymob's cents), `currency`
`EGP`, `payment_methods` `[PAYMOB_CARD_INTEGRATION_ID]`, `special_reference`
`outingId:uid:kind:timestamp`, `notification_url` `<backend>/api/payments/paymob/webhook` and
`redirection_url` `<backend>/api/payments/paymob/done`. `<backend>` is
`https://$VERCEL_PROJECT_PRODUCTION_URL` (set by Vercel), never the request's Host header. What was
started (`reference`, `outingId`, `uid`, `kind`, `amount`, `pointsUsed`) is saved in
`paymobOrders/{intention_order_id}` for the webhook. The user is checked before the Paymob keys.
`billing_data` holds the payer's real `email` and `phone_number` from `users/{uid}` (the mobile
`01…` sent as `+201…`) and their name split into `first_name` / `last_name` (never `NA`; only a missing phone or email falls back to
`+201000000000` / `member@5rooga.app`).

- **Request** `{ "outingId": "...", "kind": "share" | "deposit", "amount": 76000, "pointsUsed": 200 }`
  (amount in piastres, after the points discount).
- **Answer 200:** `{ "checkoutUrl": "https://accept.paymob.com/unifiedcheckout/?publicKey=...&clientSecret=..." }`.
  The app opens it in the browser. Nothing is paid yet. Errors as `/online` (400, 403, 409, 422
  `AMOUNT_MISMATCH` with `expectedAmount`), 502 `PAYMOB_FAILED` (the message carries Paymob's status
  and short reason: its `detail` or `message`, otherwise its answer as JSON, e.g.
  `Paymob 400: {"billing_data":{"phone_number":["This field is required."]}}`, never a key), 503
  `PAYMOB_NOT_SET_UP`. A deposit already sent by InstaPay (`depositsPending`) is refused with 409
  `ALREADY_PAID`; a card page opened before that still counts, and the webhook then clears the
  pending mark.

### `POST /api/payments/paymob/webhook`

Paymob's "transaction processed" callback (sent automatically: it is the intention's
`notification_url`, `<BACKEND_URL>/api/payments/paymob/webhook`). Checks the `?hmac=` (HMAC-SHA512
of the documented fields with `PAYMOB_HMAC_SECRET`; 401 if wrong), ignores failed or pending
transactions, reads what was paid from `paymobOrders/{obj.order.id}` (the order id is signed;
`merchant_order_id` is not, so it is never trusted; an unknown order is ignored), handles each
transaction id once (`paymobTransactions/{id}`), then records the payment with `payOnline`
(`paidOnline` or deposit paid, points, outing moves on) using the `pointsUsed` saved at `/start`. Always answers 200 to Paymob once the HMAC is right; a
charge that can't be recorded (e.g. already paid) is logged and noted in `paymobTransactions/{id}`
so it can be refunded from the Paymob dashboard.

The HMAC string is these `obj` fields, in this order, joined with nothing (booleans as `true` /
`false`): `amount_cents`, `created_at`, `currency`, `error_occured`, `has_parent_transaction`, `id`,
`integration_id`, `is_3d_secure`, `is_auth`, `is_capture`, `is_refunded`, `is_standalone_payment`,
`is_voided`, `order.id`, `owner`, `pending`, `source_data.pan`, `source_data.sub_type`,
`source_data.type`, `success` (Paymob docs, "HMAC transaction callback").

### `GET /api/payments/paymob/done`

Where Paymob sends the browser afterwards: "Payment received. Go back to 5rooga." or "Payment
didn't go through." Only a message; the webhook marks the payment paid.

### Env vars (Vercel)

| Variable | Where in the Paymob dashboard (Test mode on) |
|---|---|
| `PAYMOB_SECRET_KEY` | Settings → Account info → Secret key (`egy_sk_test_...`) |
| `PAYMOB_PUBLIC_KEY` | Settings → Account info → Public key (`egy_pk_test_...`) |
| `PAYMOB_CARD_INTEGRATION_ID` | Developers → Payment integrations → the **test** Online Card integration ID |
| `PAYMOB_HMAC_SECRET` | Settings → Account info → HMAC |

Missing any of them (or `VERCEL_PROJECT_PRODUCTION_URL`, which Vercel sets itself): 503
`{ "error": "PAYMOB_NOT_SET_UP" }`, and the app says "Card payments aren't set up yet. You can pay by
InstaPay or cash." It then turns card off until it restarts, so on a deposit outing the organizer
books without deposits. `/api/health` shows `paymob: true` once all four are
set.

### Test card (sandbox)

Mastercard `5123 4567 8901 2346`, name `Test Account`, CVV `123`, expiry `12/25` as in Paymob's
docs (if the sandbox rejects the past date, use any future date). Enter the OTP the test 3-D Secure
page shows.
