# 5rooga: technical report

Draft for the Dec 15 hand-in (CSEN1114, Winter 2026). It describes the app as it is in the repo now. The full design, with every detail, is in `docs/architecture.md`; the course checklist is `docs/requirements.md`.

> **To finish before hand-in (user):** add the proposal's diagrams and the monetization model (section 1), and do a final read-through.

## 1. The idea

Groups of friends in Egypt (18–35) go out together: restaurants, cafés, padel courts, bowling, escape rooms. Splitting the bill afterwards is slow and often unfair. In 5rooga the organizer plans the outing, the friends vote on the place, everyone orders from the venue's menu in the app, and the bill splits itself exactly (service, VAT, shared dishes, deposits, a friend's birthday).

Two kinds of users:
- **Members**: friends. One of them is the **organizer** of each outing.
- **Venue managers**: they accept or reject bookings, keep their menu up to date, see the orders at the table and confirm cash payments.

Monetization: *(user: copy the model from the proposal here.)*

## 2. Architecture

```text
Flutter app (Android + iOS)
  screens/      UI, one folder per area (Material 3, "Ledger" design, light + dark)
     │  context.watch / context.read
  providers/    ChangeNotifiers: Auth, User, Venues, Outings, Payments, Notifications, Settings
     │
  services/     one class per outside system, all built in main() from .env
     │
     ├── Firebase Auth REST (identitytoolkit / securetoken)     sign-up, sign-in, token refresh
     ├── Firebase Realtime Database REST + SSE streams         all app data, security rules
     ├── Cloudinary (unsigned upload)                           profile, dish and venue photos
     ├── Vercel backend (backend/, Node)                        payments, points, AI, notifications
     │      ├── Firebase Admin SDK  → Realtime Database + Cloud Messaging
     │      └── Gemini (@google/genai)
     └── on the phone: shared_preferences, Hive, geolocator, image_picker, firebase_messaging
  logic/        pure Dart, no Flutter: money, bill split, points (unit-tested)
```

### 2.1 Demo mode and live mode

`main()` reads `.env` and builds one `Services` object (`lib/services/services.dart`).

- **Demo mode**: `DATABASE_URL` or `FIREBASE_API_KEY` is missing. Every service except the location service is null (so "Near me" still works), and the providers use fake data from `lib/services/fake_data.dart` (Youssef, Sara, Omar, Ali, Café Nile, …). Widget tests run in this mode.
- **Live mode**: both are set. Sign-in is real and all data is in the Realtime Database.
- Optional parts turn off one feature each when their key is missing, never the app:
  - no `BACKEND_URL` → online payment and the AI are off (cash still works);
  - no Cloudinary values → photo buttons are hidden with a one-line note;
  - `flutterfire configure` not run → push is off (`main()` catches the failed `Firebase.initializeApp`).
- On the server, a missing `FIREBASE_SERVICE_ACCOUNT` / `DATABASE_URL` answers `503 NOT_SET_UP`, a missing `GEMINI_API_KEY` answers `503 AI_NOT_SET_UP` ("AI suggestions aren't set up yet.").

### 2.2 State management (Provider)

`AppProviders` in `lib/app.dart` is one `MultiProvider`:

| Provider | Holds |
|---|---|
| `Provider<Services>` | the services from `.env` |
| `AuthProvider` | the session (uid, role, venueId, tokens), restore, refresh, sign-out |
| `UserProvider` (proxy of Auth) | profile, username, friends, friend requests, blocked people, points balance and history, photo |
| `OutingsProvider` (proxy of Auth + User) | the user's outings and invites (members), bookings (managers), to-dos, cart drafts, every outing action |
| `VenuesProvider` (proxy of Auth) | venues and menus, Hive cache, "Near me", manager edits |
| `PaymentsProvider` (proxy of Outings + User) | my share, cash / online choice, points to use, online pay |
| `NotificationsProvider` (proxy of Auth) | the Notifications screen's updates and the unread count |

The proxies pass the **session** to each data provider (`useSession`). When the user signs in or out, the provider loads or clears its data in a microtask (never during a build).

Provider actions are **optimistic**: the screen changes at once, the write goes to the database in the background as one small multi-path PATCH, and on failure the provider re-reads the outing and sets `lastError`. One widget (`ErrorSnackListener`) shows that error as a SnackBar on any page.

### 2.3 Live data (StreamProvider)

- `DbApi.events` opens a Firebase REST **Server-Sent Events** stream (`Accept: text/event-stream`). `db_stream.dart` parses the `put` / `patch` events into a JSON tree.
- `watchPath` (`lib/services/live_value.dart`) turns that into a stream of whole values. It reconnects after errors, refreshes the token on `auth_revoked`, stops when the rules deny the read, and after 3 failed connects falls back to polling every 5 s. `const useLiveStream = true;` is an emergency switch: set to `false`, everything polls.
- A member streams `userOutings/{uid}` and each active outing; a manager streams one query `outings?orderBy="venueId"&equalTo="<their venue>"`.
- **StreamProvider**: `LiveOuting` (`lib/widgets/live_outing.dart`) wraps the Outing, Bill, Menu and Booking-detail pages in a `StreamProvider<Outing?>`; `VenueShell` uses a `StreamProvider<List<Outing>>` for the manager's bookings. A missing outing shows a spinner, then "no longer available" with Try again.
- `LifecycleWatcher` closes the streams when the app goes to the background and, on resume, refreshes the token and reopens them.

### 2.4 Navigation and protected routes

Named routes with `onGenerateRoute` (`lib/router.dart`); ids travel as route arguments and screens read them with `ModalRoute.of(context)!.settings.arguments`.

- Member: `/` (Home), `/explore`, `/outings`, `/profile`, `/new-outing`, `/venue`, `/outing`, `/menu`, `/bill`, `/notifications`, `/rewards`, `/friends`.
- Venue manager: `/manage`, `/manage/menu`, `/manage/settings`, `/manage/booking`.
- Auth: `/auth` (sign in, or create a member account; in the demo, "Try the demo" buttons).

Guards (live mode only): signed out → sign-in; a member on a `/manage` page → member home; a manager on a member page → venue home. `SessionRedirect` moves the user to the right page when the session changes (e.g. a refused token refresh → sign-in). Logout uses `pushNamedAndRemoveUntil` so no old pages stay underneath.

### 2.5 On the phone

- **shared_preferences**: the session (the app is dark only, so there is no theme choice).
- **Hive** (`lib/services/local_cache.dart`, one box, JSON strings): the venues + menus from the last load (Explore works in airplane mode, read-only for managers), and **cart drafts** (an order changed on the menu but not confirmed yet).
- **image_picker**: camera or gallery for the profile photo, dish photos and the venue cover photo.
- **geolocator**: "Near me" on Explore (distance in km, nearest first) and "Use my location" for a manager's venue.
- **firebase_messaging**: push (section 8).

## 3. Data model (Realtime Database)

Money is always **int piastres** (1 EGP = 100). Sets are stored as `{id: true}`. Times are ISO-8601 strings.

```text
users/{uid}                 name, email, role (member | venueManager), username, photoUrl?,
                            venueId? (managers), createdAt, inboxSeenAt?,
                            friends/{uid}: {name}, blocked/{uid}: {name}, fcmTokens/{token}: true
usernames/{name}            uid                             one account per username
friendRequests/{to}/{from}  {name, username, at}            written by the backend
venueManagers/{venueId}     managerUid                      set by the admin
venues/{venueId}            name, area, kind, needsPreorder, deposit, lat, lng, photoUrl?
menus/{venueId}/{dishId}    name, price, section, description?, tags?, available, photoUrl?, position
outings/{outingId}          name, date?, organizerId, createdAt, status, venueId?,
                            venue? (frozen copy of the venue + menu), candidates/{venueId},
                            members/{uid}: {name, colorIndex, position}, joined/{uid}, declined/{uid},
                            votes/{uid}, orders/{uid}/{dishId}: qty, sharedOrders/{uid}/{dishId}: qty,
                            ordersConfirmed/{uid}, depositsPaid/{uid}, paymentStatuses/{uid},
                            exceptionReasons/{uid}, exceptionsNote?, rejectReason?, tableLabel?,
                            isLive?, served/{lineKey},
                            closedBill?: {subtotal, service, vat, depositsPaid, leftToPay,
                                          shares/{uid}: {beforeDeposit, deposit, toPay, isException}}
userOutings/{uid}/{outingId}  true                          "my outings" + invites index
notifications/{uid}/{id}    {event, title, body, route, outingId, at}      backend only
loyalty/{uid}               {points}                                       backend only
pointsHistory/{uid}/{id}    {points, label, outingId, at}                  backend only
```

Seed data (`seed/venues.json`, `seed/menus.json`, made by `dart run tool/make_seed.dart`): six invented venues (Café Nile, Sakia Rooftop, Strike Alley Maadi, Zamalek Smash Padel, The Locked Room, Puzzle Box) with coordinates; only Café Nile and Sakia Rooftop have menus.

### 3.1 Security rules (`database.rules.json`)

- Nothing is allowed unless a rule allows it. The backend's Admin SDK skips the rules; that is how online payments, deposits, points and notifications are written. A member can't write them (cash is different: the member writes `cashPending` and the manager writes `paidCash`).
- `users/{uid}` is owner-only (keeps email and push tokens private); `role` can't change; `venueId` must match `venueManagers`.
- Venues and menus: any signed-in user reads; only that venue's manager writes. Prices must be whole EGP; photo URLs must be `https://`.
- Outings: readable by members and by the venue's manager (the bookings query is allowed only for the manager's own venue, with `.indexOn: ["venueId"]`). Each field has its own write rule: members write only their own leaves (vote, order, join, payment choice), the organizer writes the name, date, members and the closed bill, the manager writes accept/reject, table, served and cash confirmed. Status moves are checked for **who** and **from which status**.
- `closedBill` can only be written in the same update that moves the outing to `billClosed`, so the shares can't be changed after people start paying.
- `test/rules_file_test.dart` checks the file (valid JSON, matches the app's roles and kinds, every outing write the app makes has a rule).

## 4. Outing status

One stored `status` per outing. The screens show it as a step and a status chip (always with text).

| `status` | Step shown | Chip | Who moves it on |
|---|---|---|---|
| `vote` | Vote | Voting | organizer: Close vote |
| `order` | Order | Ordering | whoever confirms the last order; organizer: Close orders |
| `deposits` | Deposits | Deposits | backend after the last online deposit; organizer: Confirm booking |
| `pendingVenue` | Booked | Waiting | venue manager: Accept / Reject |
| `rejected` | Booked | Not accepted + reason | organizer: Ask again |
| `confirmed` | Booked | Booked | organizer: Close the bill |
| `billClosed` | Bill | Bill open | backend after the last online share; manager after the last cash |
| `settled` | Bill | Settled | (end) |
| `cancelled` | Booked | Cancelled | organizer, from Edit outing (end) |

Every venue has a manager (the admin makes manager accounts). A booking request for a time the venue is closed (its working hours) is turned down by the server at once, with the reason "Outside working hours".

## 5. Bill split and points

Pure Dart in `lib/logic/` (no Flutter imports), unit-tested in `test/logic/`.

- `bill_split.dart`: each person pays own items + an equal part of shared items + their part of service (12% of subtotal) and VAT (14% of subtotal + service), in proportion to their item total, minus their own paid deposit. Exceptions (e.g. a birthday) pay 0; their part is split equally among the others.
- `largest_remainder.dart`: shares are whole EGP, rounded with the largest-remainder method, so they always add up exactly to "Left to pay". No piastre is lost or created.
- `explain_share.dart`: "How it splits" sheet: why one person pays what they pay.
- `points.dart`: online payments only; 1 point per full 10 EGP paid; 100 points = 10 EGP off, in blocks of 100; a share never goes below 0. The backend has the same rules in `backend/lib/points.js`.

Reference example (a test): subtotal 2,140 · service 257 · VAT 336 · deposits −400 · left to pay 2,333 EGP. Shares: You 780, Sara 645, Omar 0 (birthday), Ali 908. You pay online with 200 points: 760 EGP, and earn 76 points.

When the organizer taps **Close the bill**, the app writes the split as `closedBill` (a snapshot). Payments then use that snapshot, so everyone sees the same numbers.

## 6. APIs

### 6.1 Firebase (REST, package `http`)

| Service | Calls | In the app |
|---|---|---|
| Auth REST | `accounts:signUp`, `accounts:signInWithPassword`, `securetoken.googleapis.com/v1/token` | `AuthApi`, `AuthProvider` |
| Realtime Database REST | `GET`, `PUT`, `PATCH` (multi-path, atomic), SSE streams, `orderBy` / `equalTo` queries, `?auth=<idToken>` | `DbApi`, `UsersApi`, `VenuesApi`, `OutingsApi` |

- The ID token is refreshed 5 minutes before it expires (timer), on resume, and once after a 401. A network error never signs the user out.
- Auth errors become friendly messages: `EMAIL_EXISTS`, `WEAK_PASSWORD`, `INVALID_LOGIN_CREDENTIALS`, `TOO_MANY_ATTEMPTS_TRY_LATER`, no internet.
- An outing is created with **one root PATCH** (the outing and every member's `userOutings` entry) with a Firebase-style push id made on the phone. After that it is never written whole.

### 6.2 Cloudinary

`CloudinaryApi.upload` sends a multipart POST to `api.cloudinary.com/v1_1/<cloud>/image/upload` with an **unsigned** upload preset and a folder (`rooga/profiles`, `rooga/dishes`, `rooga/venues`) and keeps the returned `secure_url`. Thumbnails add `c_fill,w_…,h_…,q_auto,f_auto` to the URL. If an upload fails, a dish is saved without its photo and the SnackBar says so.

### 6.3 Our backend (Vercel, `backend/`)

Node serverless functions. Each POST endpoint reads `Authorization: Bearer <Firebase ID token>`, verifies it with the Admin SDK and answers errors as `{ "error": "CODE", "message": "..." }` (400 bad input, 401 bad token, 403 not allowed, 404 not found, 409 wrong state / already paid, 422 amount mismatch, 502/504 AI failed, 503 not set up). Secrets live only in Vercel env vars (`FIREBASE_SERVICE_ACCOUNT`, `DATABASE_URL`, `GEMINI_API_KEY`, optional `GEMINI_MODEL`). The app calls it through `lib/services/backend_api.dart` (15 s timeout for payments, 20 s for AI, 10 s for notify).

| Endpoint | Request → answer |
|---|---|
| `GET /api/health` | → `{ok, service, time, firebase: bool, gemini: bool}` (never key values) |
| `POST /api/payments/online` | `{outingId, kind: "share" or "deposit", amount, pointsUsed}` → `{ok, status: "paidOnline", amount, pointsUsed, pointsEarned, balance, outingStatus}` |
| `POST /api/ai/split-rules` | `{outingId, text}` (organizer only) → `{exceptions: [{memberId, reason}], note, ignored}` |
| `POST /api/ai/venue-suggestions` | `{prompt, groupSize}` → `{suggestions: [{venueId, reason}]}` (at most 3) |
| `POST /api/notify` | `{event, outingId, to?}` → `{ok, recipients, pushed}` |

**Card payments go through Paymob in test mode** (no real money; `/api/payments/paymob/start` and the Paymob webhook; the old simulated `/api/payments/online` answers 410). The server checks that the caller is going, the outing is in the right status, it isn't paid yet, the points are a multiple of 100 and not more than allowed, and the amount equals the closed-bill share minus the points discount (or the venue's deposit). Then **one atomic multi-path update** marks it paid, adds the points history entries and changes the balance with `ServerValue.increment`. After that, a transaction moves the outing on if this was the last payment (`deposits → confirmed`, since deposits open only after the venue accepted, or `billClosed → settled`). InstaPay works like cash: the member writes `instapayPending` and the manager `paidInstapay`.

**Cash** needs no backend: the member writes `cashPending`, and the manager writes `paidCash`; the last confirmation settles the outing.

Backend tests: `npm test` (`node --test`) on the pure functions in `backend/lib/` (points, outing flow, payments, split rules, venue suggestions, notify), with a fake database.

## 7. AI design (Gemini)

Two features, both on real app data, both through the backend (the key never reaches the phone), both **suggest only**: the server writes nothing, the user checks the preview and taps Apply / Add.

**1. Split rules from a sentence** (Bill → Review exceptions → "Describe it"). The organizer types e.g. "It's Omar's birthday, he doesn't pay". The server sends Gemini only the going members' ids and names (no prices, no emails) with a JSON schema in which `memberId` is an **enum of those ids**, so the model can't invent people. `backend/lib/splitRules.js` then keeps an exception only for a going member who hasn't paid, with a 1–30 character reason, once each, and only if someone still pays. Anything else (e.g. "Sara covers Mariam") is listed under "Not applied". Apply calls the same `setExceptions` as the manual list.

**2. Venue suggestions** (New outing → "Suggest places"). The member describes what the group wants ("Something active and cheap near Zamalek"); the app sends it with the group size. The server sends Gemini a short list of our venues (id, name, kind, area, average dish price, deposit; at most 30) with `venueId` as an enum. It drops unknown ids and duplicates and keeps at most 3, each with a short reason. "Add to places" ticks them under "Where?".

Safety and reliability:
- `temperature: 0`, `responseMimeType: application/json` + `responseSchema`, 8 s timeout on the server.
- The prompt says the user's text is data, not instructions; the enums and the server-side checks mean a bad answer can't name a person or a venue that isn't there.
- **Fallbacks, always visible:** the manual exceptions list is always under the AI box ("Or pick people"), and "Pick places yourself" closes the suggestions sheet. No key → "AI suggestions aren't set up yet."; timeout or error → a short message, and the manual way still works.

## 8. Push notifications (FCM)

- **App**: `PushService` (`lib/services/push_service.dart`, live mode only) asks for permission, saves the token at `users/{uid}/fcmTokens/{token}` and deletes it on sign-out.
  - App open: the message shows as a SnackBar with an **Open** action, and the Notifications list reloads.
  - Background / closed: the system shows it; a tap (`onMessageOpenedApp` / `getInitialMessage`) opens the right page through `deep_links.dart`, which allows only `/outing`, `/bill`, `/menu`, `/manage/booking` (with an outing id) and `/friends`; anything else opens `/notifications`. The route guards still apply.
- **Backend** `/api/notify` checks the caller and the outing's state, works out the recipients itself, writes each recipient's notification entry (fixed id, so a retry doesn't duplicate) and sends the push with `sendEachForMulticast`. Dead tokens are removed.
- Events: invited, placeChosen, bookingRequested, bookingAccepted, bookingRejected, billClosed, cashPending, cashConfirmed, settled. The app sends them fire-and-forget after its own write succeeded; the payment endpoint sends bookingRequested and settled itself.
- **Notifications screen** (the bell on Home): every update from `notifications/{uid}`. Friend requests and acceptances come from `/api/friends/request` and `/api/friends/accept` and open Friends.

## 9. Testing

`flutter test` runs everything without a network: `http`'s `MockClient` for every HTTP service, fake `OutingsApi` streams, `SharedPreferences.setMockInitialValues` and Hive in a temp folder.

| Folder | Covers |
|---|---|
| `test/logic/` | the bill split (reference example, shared dish, deposits, birthday, rounding), points, money, dates |
| `test/models/` | JSON round trips, status model, closed bill |
| `test/services/` | Auth REST, database REST and SSE parsing, live stream reconnect/polling, writes, Cloudinary, cache, deep links |
| `test/providers/` | auth restore/refresh/sign-out, live outings, payments (online, points, 422), notifications, venues cache |
| `test/screens/`, `test/widgets/` | forms and validation, route guards, the outing flow, booking accept/reject, cash and settle, AI sheets with fallbacks, empty/error states on every tab, tablet and landscape layout |
| `test/rules_file_test.dart` | the security rules file |

Backend: `npm test` in `backend/`. Live steps (real devices and consoles) are in `docs/live-checks.md`.

## 10. Key decisions and deviations from the plan

1. The plan's `planning` status is stored as its three real steps (vote, order, deposits).
2. The manager's bookings query is `orderBy="venueId"` (plan: `venueManagerId`); every manager check looks up `venueManagers/{venueId}`, which can't go stale.
3. Every venue has a manager, made by the admin; managers can't sign up in the app.
4. Friends are two-way: you send a request to a username, and they accept or decline. No email search, no contacts access.
5. A venue's working hours: a missing day is closed, and no hours at all means always open.
6. The backend trusts the organizer's write-once bill snapshot. It only checks that the shares add up to "Left to pay" (re-writing the split in JavaScript would duplicate the core logic).
7. Online payment is one atomic multi-path update with `ServerValue.increment` for points, then a transaction only for the status move.
8. Logout uses `pushNamedAndRemoveUntil` (plan: `pushReplacementNamed`) so no pages stay below.
9. No separate Cart or Rewards providers: drafts go through `OutingsProvider`, rewards through `UserProvider`.
10. Card payments use Paymob's test mode; deposits paid by card earn points too.
11. The session is kept in plain shared_preferences; `flutter_secure_storage` would be the production choice.
12. `firebase_options.dart` is still the placeholder that throws, and there is no `google-services.json` yet. After `flutterfire configure` both are meant to be committed, because they are public client config.
13. Out of scope: double-points promotions.
14. Local reminders were cut: push covers the notifications, and scheduling would need the extra `timezone` package.
15. Venue suggestions use the organizer's description of the group plus the group size; the app does not send the phone's location (the endpoint accepts one, unused).
16. Venue managers have no Notifications screen: booking requests and cash to confirm show in their Bookings list (and as pushes).
17. Split rules support only "X pays 0" (an exception). "One person covers another" is not part of the split rules, so the AI lists it under "Not applied".
18. The backend is warmed up by opening `/api/health` before the demo (by hand), not by the app at launch.

## 11. Known limitations

- Two payments by the same member at the very same moment could both pass the points check (acceptable for a simulated payment).
- Signing out while offline can't delete the phone's push token, so the old user's pushes may still reach that phone until the token changes.
- Uploaded images are never deleted from Cloudinary (that needs a signed request).
- Push is demoed on Android only (iOS push needs a paid Apple account).
- A member sees friends' first letters, not their photos (`users/{uid}` is owner-only).

## 12. Course requirements: where each one is met

| # | Requirement | Where it is met |
|---|---|---|
| A1 | Modern design, usable forms, validation, feedback | "Ledger" theme (`lib/theme/`), shared widgets (`TicketCard`, `SplitBar`, `StatusChip`); validated forms: sign-in/up (`auth_form_screen.dart`), edit profile, add friend, dish editor, new outing, reject reason; SnackBars and confirm sheets for every action |
| A2 | Responsive layouts, loading/empty/error states | loading, empty and error-with-Retry states on Home, Outings, Notifications, Bookings, Explore, Rewards, venue pages, Profile and every outing page (`LiveOuting`); `NavigationRail` from 600 dp on tablets and in landscape (`lib/widgets/nav_scaffold.dart`) |
| B1 | Firebase Auth: register, login, logout, persistent session | `AuthApi` (Auth REST), `AuthProvider` (session in shared_preferences, timed refresh), `AuthFormScreen`, logout on Profile and Venue settings |
| B2 | Editable profile with image; roles | Profile: Edit profile (name), photo by camera/gallery (`ProfilePhotoButton`), username; roles member / venueManager with route guards and rules |
| C1 | Persistent data in Realtime Database | section 3: users, venues, menus, outings, userOutings, loyalty, pointsHistory, notifications |
| C2 | Media storage + a REST API | Cloudinary uploads (`CloudinaryApi`); our Vercel REST API (section 6.3); Gemini through it |
| C3 | Database design, authorization, security rules | section 3 and `database.rules.json` (owner-only users, per-field outing writes, backend-only money and points) |
| D1 | Provider + StreamProvider for a live stream | `MultiProvider` + proxies (`lib/app.dart`); `StreamProvider<Outing?>` in `LiveOuting`, `StreamProvider<List<Outing>>` in `VenueShell` |
| D2 | Async loading, error handling, real-time UI | loading/error getters on providers, `ErrorSnackListener`, SSE streams with reconnect and polling fallback |
| E1 | Several screens, routing with parameters, protected routes, back navigation | `lib/router.dart`: named routes, ids as arguments, guards by sign-in and role, `SessionRedirect` |
| F1 | AI through an LLM API on real app data | section 7: split rules from the organizer's sentence; venue suggestions over the venues and menus in the database |
| G1 | Camera / gallery, upload and show images | profile, dish and venue cover photos (`image_picker` → Cloudinary → `DishPhoto`, `PersonAvatar`) |
| G2 | One more device capability | GPS: "Near me" on Explore, "Use my location" for a venue (`LocationService`) |
| H1 | FCM event-driven notifications | `/api/notify` with 9 events; the app calls it after each event (`OutingsProvider`) |
| H2 | Foreground and background handling, tap opens the right screen | `PushService` (SnackBar with Open; `onMessageOpenedApp`, `getInitialMessage`) + `deep_links.dart` |
| I1 | Hive / SharedPreferences | session + theme (shared_preferences); venue cache + cart drafts (Hive) |
| J1 | One complete workflow between two accounts | member plans and books → manager accepts → orders at the table, "Served" board → bill closed → online pay / cash confirmed by the manager → settled (`docs/demo-script.md`) |
| J2 | Persisted and updated in real time | every step is written to the Realtime Database and arrives on the other phone through the streams |
| Opt | Optional extras | search and filters on Explore, simulated online payments with points, offline venue cache, accessibility (labels, 48 dp targets, text with every status colour), deep link from push |
