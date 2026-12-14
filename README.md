# 5rooga (package: rooga)

A Flutter app (Android + iOS) for splitting the bill when friends go out in groups in Egypt.
Everyone orders from the venue's menu in the app, and the bill splits itself exactly (service 12%,
VAT 14%, deposits, birthdays, whole-EGP shares that always add up). Venue managers accept bookings,
edit their menu and confirm cash payments.

See `CLAUDE.md` for the rules of the project, `docs/architecture.md` for the design,
`docs/requirements.md` for the course checklist and `docs/live-checks.md` for the step-by-step checks
on a real phone.

## Screenshots

| Member | Venue manager |
|---|---|
| ![Member: Home, Explore, an outing](docs/screenshots/member-1.png) | ![Manager: bookings, a booking](docs/screenshots/manager-1.png) |
| ![Member: menu, bill, profile](docs/screenshots/member-2.png) | ![Manager: menu, venue](docs/screenshots/manager-2.png) |

The evaluation runbook (pitch, 15-minute demo, fallbacks) is `docs/demo-script.md`.

## Quick start: demo mode (no keys at all)

The app runs without any account or key. It then uses fake data (Youssef, Sara, Omar, Ali and
Mariam, and invented venues such as Café Nile and Zamalek Smash Padel).

1. Install Flutter (stable) and run `flutter pub get`.
2. Copy `.env.example` to `.env` and **leave every value empty**. The file must exist because
   `pubspec.yaml` lists it as an asset, but empty values are fine. Never commit `.env`.
3. `flutter run`. On Windows, if the Android build fails on Gradle's cache folder, run it with a short
   Gradle folder: `$env:GRADLE_USER_HOME='C:\g'; flutter run` (PowerShell).
4. The app opens on the sign-in page, which in demo mode shows two buttons instead of the form:
   **Try the demo as Youssef** (a member) or **Try the demo as Café Nile** (its venue manager).

In demo mode you can plan an outing, vote, order, pay deposits, close the bill, see each share,
pay (card, InstaPay or cash; a demo card payment is fake and earns points), use "Near me" (GPS). The app is dark
mode only. Nothing is saved to a server. The AI buttons say "AI suggestions are off in demo mode." and the
manual choice is always there.

## Which key turns on which feature

Each key turns on one part. A missing key never crashes the app: that one feature is off and the app
says so in plain words.

App keys go in `.env` (see `.env.example`). Restart the app after changing `.env`; hot reload does
not read it again.

| Key (in `.env`) | Turns on | Without it |
|---|---|---|
| `DATABASE_URL` **and** `FIREBASE_API_KEY` | Live mode: sign up / log in / log out (Firebase Auth REST), real data in the Realtime Database, live outing and booking updates, the Hive venue cache for offline Explore | Demo mode with fake data (both keys are needed; one alone is still demo) |
| `CLOUDINARY_CLOUD_NAME` + `CLOUDINARY_UPLOAD_PRESET` | Profile, dish and venue photos uploaded from camera or gallery | "Profile photos aren't set up yet." / dishes are saved without a photo |
| `BACKEND_URL` | The Vercel backend: card payments (Paymob test mode) and deposits with points, AI "who pays 0", AI "Suggest places", notifications and push sent to the others | InstaPay and cash only ("Card payments aren't set up yet."; deposits are sent by InstaPay), the AI sheets show the manual list, no one else is notified |

Server keys go in **Vercel** (never in `.env` or the repo). Details in `backend/README.md`.

| Key (in Vercel) | Turns on | Without it |
|---|---|---|
| `FIREBASE_SERVICE_ACCOUNT` + `DATABASE_URL` | Every backend endpoint except health (payments, AI, notify) | 503 `NOT_SET_UP` → the app shows its "not set up" message |
| `PAYMOB_SECRET_KEY` + `PAYMOB_PUBLIC_KEY` + `PAYMOB_CARD_INTEGRATION_ID` + `PAYMOB_HMAC_SECRET` (test keys) | Card payments through Paymob's sandbox | 503 `PAYMOB_NOT_SET_UP` → "Card payments aren't set up yet. You can pay by InstaPay or cash." |
| `GEMINI_API_KEY` (optional `GEMINI_MODEL`) | The two AI endpoints | 503 `AI_NOT_SET_UP` → "The server isn't set up for AI yet." |

And one console step:

| Step | Turns on | Without it |
|---|---|---|
| `flutterfire configure` (writes `lib/firebase_options.dart` and `android/app/google-services.json`) | Push notifications on the phone (FCM): foreground banner, tap opens the outing | Push is off (the debug console says "Push notifications are off"); the Notifications screen still works |

## Live setup (once)

Do these in order. Each step has a full check in `docs/live-checks.md`.

1. **Firebase project.** Create a project in the Firebase console. Add a **Realtime Database** and
   copy its URL into `.env` as `DATABASE_URL`. Copy the web API key (Project settings → General) into
   `FIREBASE_API_KEY`. In **Authentication → Sign-in method** enable **Email/Password**.
2. **Rules.** Publish `database.rules.json` (see [Security rules](#security-rules) below).
3. **Seed.** Import the venues and menus (see [Seed](#seed-venues-and-menus) below).
   Then give every venue a manager (at least Café Nile), see
   [Venue manager accounts](#venue-manager-accounts-admin-only) below.
4. **Cloudinary.** Create an **unsigned** upload preset named `rooga_unsigned` (folder `rooga`, max
   5 MB). Put the cloud name and preset name in `.env`. The app holds no Cloudinary secret
   (`docs/live-checks.md`, P1-T9).
5. **Backend.** Deploy `backend/` on Vercel, set its env vars, and put its URL in `.env` as
   `BACKEND_URL` (see `backend/README.md`). Open `<BACKEND_URL>/api/health` to check it.
6. **Push.** Run `flutterfire configure` for Android and commit the files it writes (they are
   public client settings) (`docs/live-checks.md`, P5-T5).

**Test accounts** used in the live checks and the demo (the passwords are given to the graders
separately and are never written in this repo):

| Email | Role |
|---|---|
| `youssef@5rooga.test` | member (organizer in the demo) |
| `sara@5rooga.test` | member |
| `nile@5rooga.test` | venue manager of Café Nile |
| `strike@5rooga.test` | venue manager of a second venue |

`dart run tool/test_accounts.dart` prints the console steps to set these up for the end-to-end
check (`docs/live-checks.md`, "Change #14"). It only prints; it never writes to Firebase.

## Venue manager accounts (admin only)

Venue managers don't sign up in the app: the admin makes their account, and every venue has one
manager. Members create their own account on the sign-in page. For each venue:

1. **Authentication → Users → Add user**: the manager's email (e.g. `nile@5rooga.test`) and a
   password. Copy the new user's **User UID**.
2. **Realtime Database → Data**, add (with **+**):
   - `users/<uid>` with `name` (e.g. `Nile Manager`), `role` = `venueManager` and
     `venueId` = the venue's id (e.g. `cafe-nile`).
   - `venueManagers/<venue id>` = `<uid>`.
3. Give the manager their email and password. They sign in on the normal sign-in page and the app
   opens the venue's **Bookings**, because it reads the role from `users/<uid>`.

The rules make sure nobody does this from the app: a new profile is always a `member`, the role and
venue never change, and `venueManagers` has no write rule (only the console writes it).

## Tests

```
dart format .
flutter analyze        # must say "No issues found"
flutter test           # app tests: bill split, points, providers, screens, rules file
cd backend; npm install; npm test     # backend tests (node --test)
```

No test touches the network: the app tests use fake services, `http`'s `MockClient` and
`SharedPreferences.setMockInitialValues`; the backend tests use a fake database and a fake Gemini.
The reference bill from `CLAUDE.md` (Left to pay 2,333 EGP; You 780, Sara 645, Omar 0, Ali 908) is
a test in `test/logic/bill_split_test.dart`.

## How the app is built

- `lib/screens/`: one folder per area (welcome = sign in, shell, home, explore, outings, notifications, profile, new outing,
  outing, menu, bill, rewards, and the venue manager's `venue/`).
- `lib/providers/`: ChangeNotifiers in one `MultiProvider` (`lib/app.dart`): auth, user, outings,
  venues, payments, notifications, settings. The outing screen and the manager's bookings use a
  `StreamProvider` over the database's live stream.
- `lib/services/`: everything that talks to the outside: Auth REST, Realtime Database REST (with a
  live stream), the backend, Cloudinary, the Hive cache and location. `Services.fromEnv` builds only
  what `.env` allows; a missing service means fake data or a feature turned off.
- `lib/logic/`: pure Dart, unit-tested: money in int piastres, the bill split, points.
- `backend/`: the Vercel functions (`backend/README.md`).

Routes are named (`lib/router.dart`); ids travel as route arguments, and the guards send signed-out
users to `/auth` and keep members and venue managers on their own pages.

## Security rules

`database.rules.json` holds the security rules of the Realtime Database. The committed file is the
source of truth: publish it again every time it changes, and never edit the rules only in the console.

To publish:

1. Open the Firebase console → your project → **Build → Realtime Database → Rules**.
2. Select everything in the editor and delete it.
3. Paste the whole content of `database.rules.json`.
4. Click **Publish**. If the console shows an error, nothing was published: fix the file, not the
   console.

Publishing replaces the console's test mode (open to anyone) with these rules. After that, every
request needs a signed-in user (`?auth=<idToken>`), and the Vercel backend writes the protected parts
(online payment statuses, paid deposits, points, notifications) with the Admin SDK, which skips the
rules.

`flutter test` checks the file before you paste it (`test/rules_file_test.dart`): it must be valid
JSON, and its venue kinds, roles and username letters must match the app's.

In short, the rules say:

- Nothing is allowed unless a rule allows it, and only signed-in users get anything.
- `users/{uid}`: only the owner reads or writes it; the role and username can't change. Any
  signed-in user may read someone's `name`, `photoUrl` and `username` (to find friends). The
  `phone` (an Egyptian mobile) is also readable by the manager of a venue the member booked: the
  manager first writes `venueGuests/{venueId}/{uid}: outingId`, which the rules accept only when
  that member is in that outing at their venue.
- `usernames/{username}`: anyone reads one name (also before sign-up, to check it's free); a
  username can be claimed once, first come first served, only for yourself.
- `friendRequests/{to}/{from}`: the receiver reads their requests; the sender or the receiver can
  delete one (cancel / decline). Sending and accepting go through the backend
  (`/api/friends/request`, `/api/friends/accept`), which writes both friend lists;
  `/api/friends/remove` removes a friend on both sides or blocks someone.
- `venues`, `menus`: any signed-in user reads; only a venue's manager edits its venue
  and menu (prices in whole EGP). `venueManagers` is set by the admin in the console only.
- `outings/{id}`: its members and the manager of its venue read it. Each part has its own write
  rule: the organizer edits name, date and members; each member writes only their own votes and
  orders; the manager answers the booking and confirms cash; status moves follow the status model.
- `depositsPaid`, online `paymentStatuses`, `loyalty`, `pointsHistory`, `notifications`: only the
  backend writes them; the owner reads their own points and notifications. The one exception: the
  venue's manager confirms a deposit sent by InstaPay (`depositsPending`, change #29).

### Rules Playground matrix (P6-T3)

Check the published rules in the console: **Realtime Database → Rules → Rules Playground**. For each
row pick the simulation type, type the location, turn **Authenticated** on (any provider) and paste
the UID of the person in "Who", add the data for set/update, and click **Run**. Write ✅ in
"Result" when the console's answer matches "Expected", or ❌ and what it said.

The Playground runs against the **real data** in your database, so first prepare:

- A booked outing (status `confirmed`) at **Café Nile** (`cafe-nile`), organized by Youssef, with
  Sara going. Copy its id from Data → `outings` as `<oid>`, and one dish id from
  `outings/<oid>/venue/menu` as `<dish>`.
- Café Nile linked to its manager (`venueManagers/cafe-nile` holds the manager's uid).
- The uids from **Authentication → Users**:
  - **Member** = Youssef (`<memberUid>`), a member and the organizer of `<oid>`.
  - **Manager** = Café Nile's manager (`<managerUid>`).
  - **Stranger** = a signed-in user who is not in `<oid>` and doesn't run Café Nile, e.g. the second
    manager (`<strangerUid>`).
  - `<saraUid>` = Sara, and `<username>` = Youssef's username (`users/<memberUid>/username`).

Nothing is really written: the Playground only simulates.

| # | Who | Type | Location | Data | Expected | Why | Result |
|---|---|---|---|---|---|---|---|
| 1 | Member | read | `/users/<memberUid>` | | allow | own profile | |
| 2 | Stranger | read | `/users/<memberUid>` | | deny | profiles are private | |
| 3 | Manager | read | `/users/<memberUid>` | | deny | profiles are private | |
| 4 | Member | update | `/users/<memberUid>` | `{"name": "Youssef M"}` | allow | edit own name | |
| 5 | Member | update | `/users/<memberUid>` | `{"role": "venueManager"}` | deny | the role can't change | |
| 6 | Stranger | set | `/users/<memberUid>/name` | `"Hacker"` | deny | not the owner | |
| 7 | Stranger | read | `/usernames/<username>` | | allow | find a friend by username | |
| 8 | Stranger | read | `/venues` | | allow | any signed-in user | |
| 9 | Signed out (Authenticated off) | read | `/venues` | | deny | sign-in needed | |
| 10 | Manager | update | `/venues/cafe-nile` | `{"name": "Café Nile Zamalek"}` | allow | own venue | |
| 11 | Member | update | `/venues/cafe-nile` | `{"name": "Café Nile Zamalek"}` | deny | not the manager | |
| 12 | Manager | set | `/menus/cafe-nile/<dish>/price` | `4500` | allow | 45 EGP, whole EGP | |
| 13 | Manager | set | `/menus/cafe-nile/<dish>/price` | `4550` | deny | not whole EGP | |
| 14 | Stranger | set | `/menus/cafe-nile/<dish>/price` | `4500` | deny | not the manager | |
| 15 | Stranger | set | `/venueManagers/cafe-nile` | `"<strangerUid>"` | deny | only the admin links managers | |
| 16 | Member | read | `/outings/<oid>` | | allow | a member | |
| 17 | Manager | read | `/outings/<oid>` | | allow | manager of its venue | |
| 18 | Stranger | read | `/outings/<oid>` | | deny | not in the outing | |
| 19 | Manager | read | `/outings` | | deny | only the query for their own venue | |
| 20 | Member | set | `/outings/<oid>/orders/<memberUid>/<dish>` | `2` | allow | own order | |
| 21 | Member | set | `/outings/<oid>/orders/<saraUid>/<dish>` | `2` | deny | someone else's order | |
| 22 | Stranger | set | `/outings/<oid>/orders/<strangerUid>/<dish>` | `1` | deny | not a member | |
| 23 | Member | set | `/outings/<oid>/name` | `"Friday dinner"` | allow | organizer | |
| 24 | Manager | set | `/outings/<oid>/name` | `"Friday dinner"` | deny | not the organizer | |
| 25 | Member | set | `/outings/<oid>/status` | `"cancelled"` | allow | organizer cancels | |
| 26 | Member | set | `/outings/<oid>/status` | `"settled"` | deny | not from `confirmed` | |
| 27 | Stranger | set | `/outings/<oid>/status` | `"cancelled"` | deny | not the organizer | |
| 28 | Manager | set | `/outings/<oid>/status` | `"rejected"` | deny | answers only while `pendingVenue` | |
| 29 | Manager | set | `/outings/<oid>/tableLabel` | `"T4"` | allow | the venue's manager | |
| 30 | Member | set | `/outings/<oid>/tableLabel` | `"T4"` | deny | the venue has a manager | |
| 31 | Member | set | `/outings/<oid>/depositsPaid/<memberUid>` | `true` | deny | backend only | |
| 32 | Member | set | `/outings/<oid>/paymentStatuses/<memberUid>` | `"paidOnline"` | deny | backend only | |
| 33 | Stranger | set | `/outings/test-new` | `{"name": "Test", "organizerId": "<strangerUid>", "status": "vote", "members": {"<strangerUid>": {"name": "Test", "colorIndex": 0}}}` | allow | create own outing | |
| 34 | Stranger | set | `/outings/test-new` | same, but `"organizerId": "<memberUid>"` | deny | organizer must be the caller | |
| 35 | Member | read | `/userOutings/<memberUid>` | | allow | own list | |
| 36 | Stranger | read | `/userOutings/<memberUid>` | | deny | someone else's list | |
| 37 | Stranger | set | `/userOutings/<strangerUid>/<oid>` | `true` | deny | not a member of `<oid>` | |
| 38 | Member | read | `/loyalty/<memberUid>` | | allow | own points | |
| 39 | Member | set | `/loyalty/<memberUid>/points` | `9999` | deny | backend only | |
| 40 | Stranger | read | `/loyalty/<memberUid>` | | deny | someone else's points | |
| 41 | Manager | read | `/pointsHistory/<memberUid>` | | deny | someone else's history | |
| 42 | Member | read | `/notifications/<memberUid>` | | allow | own notifications | |
| 43 | Member | set | `/notifications/<memberUid>/test` | `{"title": "Hi"}` | deny | backend only | |

The manager's Bookings list reads `outings` with a query (order by `venueId`, equal to their own
venue). Check that one in the app: signed in as the manager, Bookings shows Café Nile's outings.

## Seed (venues and menus)

`dart run tool/make_seed.dart` writes the fake venues (with their coordinates and
working hours) and menus to `seed/`:

1. In the console, Realtime Database → Data, select the **`venues`** node → ⋮ → Import JSON →
   `seed/venues.json`.
2. Select the **`menus`** node → ⋮ → Import JSON → `seed/menus.json`.

Importing at a node replaces only that node (it doesn't touch `venueManagers`). Importing
still works after publishing the rules, because the console is not limited by them.
`seed/database.json` holds both nodes for an **empty** database only: importing it at the root
replaces the whole database, users included.

## Fresh test data (reset the database)

Old test data (outings, friend codes, accounts from before usernames) can get in the way.
`tool/fresh_database.dart` builds a clean database: the 6 venues with menus and working hours,
and one manager account per venue. It only writes a local file.

1. Firebase console → Authentication → Users: delete the old test users. Then **Add user** once
   per venue: `nile@`, `sakia@`, `strike@`, `padel@`, `locked@`, `puzzle@` + `5rooga.test`.
2. Run it with each manager's **User UID**:
   ```
   dart run tool/fresh_database.dart cafe-nile=<uid> sakia-rooftop=<uid> strike-alley=<uid> smash-padel=<uid> locked-room=<uid> puzzle-box=<uid>
   ```
3. Realtime Database → Data → the **root** → ⋮ → Import JSON → `build/fresh_database.json`.
   This replaces everything in the database.
4. Publish `database.rules.json` again if it changed, then sign up the members in the app
   (Create new account) so their usernames and search entries are made the normal way.
