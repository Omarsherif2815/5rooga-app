# 5rooga — Implementation Plan

Nov 12, 2026 · @Omar

The frontend is nearly done, so the time left before the Dec 15, 2026 deadline goes to wiring it to real data, one layer at a time. Each phase ends with something that works across two accounts. The plan assumes the screens run on dummy data with no backend yet, and follows the approved proposal's architecture.

## Timeline

&#91;embedded content: implementation timeline · 7 phases, delivery on Dec 15\]

The phases follow what the data depends on: accounts before venues, venues before outings, and outings before the bill. The riskiest work, the live stream and the split, lands before December.

## Code structure

Screens never call `http` directly: a screen talks to a provider, the provider calls a service, and only services know URLs. This keeps the code easy to explain and test, and the existing screens only need their dummy data swapped for a provider.

```
lib/
  models/      app_user, venue, menu_item, outing, member, order, bill, points_entry
               (each with toJson and fromJson, as in Lecture 6)
  services/    auth_api.dart        Firebase Auth REST: sign up, sign in, refresh
               db_api.dart          Realtime Database REST: get, put, patch, post, delete, stream
               backend_api.dart     calls to our Vercel API
               cloudinary_api.dart  photo uploads
               local_cache.dart     Hive boxes; prefs.dart for SharedPreferences
  providers/   auth, venues, outings, cart, rewards, settings
  logic/       bill_split.dart, points.dart   pure Dart, no Flutter, unit-tested
  screens/     your existing screens
  widgets/     your existing widgets
test/          bill_split_test.dart, points_test.dart

backend/       (Vercel project)
  api/health.js
  api/ai/split-rules.js
  api/ai/venue-suggestions.js
  api/payments/online.js
  api/notify.js
  lib/firebaseAdmin.js   verifies ID tokens, database and messaging access
  lib/gemini.js
```

Secrets live only in Vercel's environment variables (`GEMINI_API_KEY`, `FIREBASE_SERVICE_ACCOUNT`). The app's `.env` holds only the database URL, the Firebase web API key, the backend URL and the Cloudinary cloud name and upload preset.

## Phase 0 — Foundation (Nov 12–14)

The app can read real data from Firebase, and an empty backend is live.

- [ ] Put the project on GitHub, adding `.env` to `.gitignore` before the first commit.
- [ ] Create the Firebase project on the Spark plan, enable Email/Password sign-in, and create the Realtime Database.
- [ ] Add the packages: provider, http, flutter\_dotenv, shared\_preferences, hive, hive\_flutter, image\_picker, geolocator, intl. Firebase messaging waits until phase 5.
- [ ] Create `.env` and an `.env.example` without values; load `.env` in `main()` before `runApp` (Lecture 6).
- [ ] Write the models with `toJson` and `fromJson`.
- [ ] Write `db_api.dart`: one place that builds URLs, adds `?auth=<token>` (Lecture 7) and turns error responses into exceptions.
- [ ] Seed 5 venues with menus as a JSON file and import it from the Firebase console.
- [ ] Create the Vercel project with an `/api/health` endpoint and deploy it.

**Done when:** the venue list shows the seeded venues from the database, and `/api/health` answers. Use test-mode database rules for these three days only; phase 1 locks them.

## Phase 1 — Accounts and profiles (Nov 15–18)

Members and managers can sign up, stay logged in and edit their profiles.

- [ ] `AuthProvider` with sign-up and sign-in against the Firebase Auth REST API, keeping the token, user id and expiry (Lecture 7).
- [ ] Show a SnackBar for each error code: `EMAIL_EXISTS`, `WEAK_PASSWORD` and `INVALID_LOGIN_CREDENTIALS`. New Firebase projects send that last one instead of `EMAIL_NOT_FOUND` or `INVALID_PASSWORD`.
- [ ] Persistent session: save the ID token, refresh token, user id and expiry in SharedPreferences. On launch, refresh the token if it has expired and open Home directly.
- [ ] Refresh the token shortly before it expires, since ID tokens last one hour.
- [ ] Logout clears the saved session and returns to `/auth` with `pushReplacementNamed`.
- [ ] On sign-up, write `users/{uid}` with the name and role (`member` or `venueManager`).
- [ ] Wrap the app in `MultiProvider`, with `ChangeNotifierProxyProvider` passing the token to every data provider.
- [ ] Route guards in `onGenerateRoute`: logged-out users go to `/auth`, and only managers can open `/manage` routes.
- [ ] Profile photo: image\_picker (camera or gallery, `imageQuality` 80, `maxWidth` 1080), Cloudinary upload, then save `photoUrl`.
- [ ] Lock the database: `auth != null` everywhere, and only the owner can write to `users/{uid}`.

**Done when:** a member and a manager each sign up, add a photo, close and reopen the app still logged in, and log out.

## Phase 2 — Venues, menus and caching (Nov 19–22)

Managers run their venue in the app, and members can browse venues, even offline.

- [ ] Manager venue profile and menu editor write to `venues/{id}` and `menus/{venueId}`, with photos through Cloudinary.
- [ ] `VenuesProvider` fetches venues, with search, category FilterChips and a price filter.
- [ ] GPS with geolocator: ask permission, get the position, show the distance to each venue, and sort by "near me". The lectures haven't covered this yet, so follow the package docs.
- [ ] Hive cache: show cached venues and menus first, then fetch, show and save the fresh copy (the Lecture 5–6 pattern).
- [ ] The venue details screen reads the venue id from its route arguments (`ModalRoute`, Lecture 5) and loads the menu.
- [ ] Pull to refresh on the venue list, with loading, empty and error states.
- [ ] Database rules: venues and menus are readable by signed-in users and writable only by that venue's manager.

**Done when:** a manager edits a menu item and a member sees the change after pulling to refresh, and the venue list still shows in airplane mode.

## Phase 3 — Outings, booking and live data (Nov 23–28)

The group and the venue see each other's actions live. This is the riskiest part, so it comes before the bill.

- [ ] Create an outing (POST to `outings`), then invite friends by writing `members/{uid}` and `userOutings/{uid}/{outingId}`.
- [ ] Home lists my outings through `userOutings`.
- [ ] Live stream in `db_api.dart`: a GET with the header `Accept: text/event-stream`, reading `put` and `patch` events into an `Outing` and reconnecting with a fresh token on `auth_revoked`.
- [ ] StreamProvider on the outing screen, and on the manager's bookings (`orderBy="venueManagerId"` with `.indexOn`, as in Lecture 7).
- [ ] Close the stream when the app is paused and reopen it on resume (`didChangeAppLifecycleState`, Lecture 4).
- [ ] Deposits: "Pay my deposit" marks the deposit paid (written directly for now; phase 4 moves it to the backend so it earns points). Once everyone has paid, the status becomes `pendingVenue`.
- [ ] The manager accepts, or rejects with a reason, and the status changes live on every member's phone.
- [ ] Database rules: outings are readable only by their members and the venue's manager, and only the manager can set `confirmed` or `rejected`.

**Done when:** on your phone and the emulator, a deposit paid on one shows up on the other without refreshing, and the manager's accept appears instantly for the organizer.

## Phase 4 — Bill split, payments and points (Nov 29–Dec 4)

The app's core problem is solved: the bill splits itself, and every share gets paid.

- [ ] Orders: add items before going or at the table, marked personal or shared (`sharedWith`), with cart drafts kept in a Hive box.
- [ ] The manager's live orders board runs on a StreamProvider, with "Mark as served".
- [ ] Write `bill_split.dart` as a pure function: orders, members, service and VAT rates, deposits and rules go in; each person's share comes out, rounded so the shares add up to the total exactly.
- [ ] Unit-test the split: a shared dish, service and VAT, deposits, an exempt member, one person covering another, and rounding.
- [ ] Closing the bill (organizer only) writes `bill` and sets the status to `billClosed`.
- [ ] Backend `/api/ai/split-rules`: Gemini with a JSON response schema. Check every returned rule (known members and items only), then show the preview for the organizer to confirm.
- [ ] Backend `/api/payments/online`: verify the ID token, check the amount equals the share minus any redeemed points, then in one atomic multi-path update mark the share paid, add to `pointsHistory` and change `loyalty.points` with `ServerValue.increment`. Deposits use the same endpoint.
- [ ] Cash: the member chooses cash and the manager marks it received. The outing becomes `settled` once every share is paid or confirmed.
- [ ] The Rewards screen shows the balance and history, and the bill screen gets the "Use points" switch.
- [ ] Database rules: the app can't write `loyalty` or `pointsHistory`, and only the backend sets `paid`.

**Done when:** a 4-person test bill with a shared dish and a birthday exception splits correctly. One person pays online and earns points, and another pays cash that the manager confirms.

## Phase 5 — Push notifications, reminders and venue suggestions (Dec 5–9)

Every workflow event reaches the right phone, and tapping it opens the right screen.

- [ ] Add firebase\_core and firebase\_messaging with `flutterfire configure`, ask for notification permission, and save the device token to `users/{uid}/fcmTokens`.
- [ ] Backend `/api/notify`: verify the caller, check they may trigger that event, look up the recipients' tokens, send with the Admin SDK, and delete tokens that no longer work.
- [ ] Call `/api/notify` after each of the 9 workflow events in the proposal, and write a matching entry to `notifications/{uid}` for the inbox.
- [ ] Foreground: show a banner. Background and closed: `onMessageOpenedApp` and `getInitialMessage` open the route named in the message, with the outing id as its argument, through a global navigator key.
- [ ] Local reminders with flutter\_local\_notifications, 1 day and 1 hour before the outing, scheduled when a member joins and cancelled if the outing is cancelled.
- [ ] A `Badge` with the unread count on the Inbox tab.
- [ ] Backend `/api/ai/venue-suggestions`: send the members' preferences and a short list of candidate venues, and get back 3 venue ids with reasons. If it fails, the organizer picks manually.

Push on iOS needs a paid Apple Developer account, so test and demo push on Android.

**Done when:** with the app closed, the organizer's phone gets "Booking accepted", and tapping it opens that outing.

## Phase 6 — Polish, tests and delivery (Dec 10–14)

Everything the brief grades is visible, tested and documented, with nothing new being built.

- [ ] Go through every screen for loading, empty and error states, form validation and dark mode.
- [ ] Check the tablet layout (NavigationRail from 600 px) and rotate the phone on every screen.
- [ ] Test the database rules in the console's Rules Playground as a member, a manager and a stranger.
- [ ] Make sure the split and points unit tests pass, and add one widget test, for example login form validation.
- [ ] README: setup steps, `.env.example`, Firebase and Vercel setup, and test accounts, with no secrets.
- [ ] Technical report: architecture, data model, API integrations, AI design and key decisions, reusing the proposal's diagrams.
- [ ] Demo script for two accounts covering the whole workflow, from creating an outing to settled. Rehearse it twice and record a backup video.

**Done when:** a fresh clone builds by following the README, and the demo runs end to end twice in a row.

**Dec 15:** submit the repository, README and report, and give the presentation and live demo.

## Risks and what to cut

| Risk | What happens | What to do |
| --- | --- | --- |
| The REST live stream is new and fiddly | Phase 3 runs late | Build it first in phase 3. Fallback: poll the outing every few seconds from a Dart `Stream`, which still feeds StreamProvider |
| The ID token expires after 1 hour | Requests and the stream fail mid-demo | Refresh the token before it expires, and reconnect the stream on `auth_revoked` |
| Gemini is slow or hits free-tier limits | An AI feature fails during the demo | Short prompts, a timeout, a manual fallback on every AI screen, and trying the demo prompts the day before |
| Push on iOS needs a paid Apple account | No push on iPhone | Demo on Android |
| Vercel's first call after a quiet period is slow | The first action in the demo lags | Open `/api/health` a minute before presenting |
| Running out of time | Features missing on Dec 15 | Use the cut list below |

**If you fall behind, cut in this order:**

1. AI venue suggestions (the split-exception AI still covers the AI requirement).
2. Double-points promotions and the points history list (keep earning, redeeming and the balance).
3. Local reminders (FCM pushes still cover notifications).
4. Tablet polish beyond switching to NavigationRail.

**Never cut** the bill split, payments with points, the live stream, push for booking events or the persistent login. They carry the core problem and most of the grade.
