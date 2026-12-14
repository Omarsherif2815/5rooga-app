# 5rooga: architecture for phases 1 to 6

Status: final design, Nov 12 2026. It is built on the existing code (models, providers, screens,
`router.dart`, `app.dart`, `db_api.dart`, `fake_data.dart`, `test/helpers.dart`) and changes as little
of it as possible. The final security rules are in `database.rules.json` at the repo root.

Read with: `CLAUDE.md` (rules, design system) and `5rooga — Implementation Plan.md` (phases).

---

## 0. The ideas everything else follows from

1. **A null service means demo mode.** `VenuesProvider([initial, api])` already works like this. Every
   provider takes optional concrete services. With none (no `DATABASE_URL`, or in widget tests) it runs
   today's in-memory code, fake friend replies included. No abstract interface + fake class pairs for
   HTTP services: tests make real services with `http/testing.dart` `MockClient`.
2. **One `Services` object**, built in `main()` from `.env`, handed to `AppProviders`.
   `Services.demo()` (everything null) is the default, so `test/helpers.dart` does not change.
3. **One shared `DbApi`** whose `token` field `AuthProvider` sets (sign-in, refresh, sign-out).
   `ChangeNotifierProxyProvider<AuthProvider, X>` passes the *session* (uid, role, venueId) to each
   data provider; the token is never copied.
4. **One stored `status` per outing.** The existing `OutingStage` UI (vote, order, deposits, booked,
   bill) becomes a getter derived from `status`. The stepper, cards and todos keep switching on
   `OutingStage`.
5. **Optimistic, synchronous provider methods; writes in the background.** Existing methods keep
   their signatures (so screens and the ~149 tests barely change). In live mode they also send one
   targeted multi-path PATCH; on failure the provider re-fetches the outing and sets `lastError`, which
   one root widget shows as a SnackBar. Only actions that need the server's answer become `Future`s
   (listed in §4.4).
6. **After creation an outing is never PUT whole.** Every action is a narrow PATCH on the acting
   person's own leaves, so two phones can't overwrite each other.
7. **Status moves are "write your own leaf, re-read, advance if complete".** Writing the *same*
   status again is allowed by the rules, so two people finishing at once is harmless. Money and points
   moves happen only on the backend, inside transactions.
8. **The backend does only what rules can't:** online payments and points, friend requests, push +
   notifications, and the Gemini calls. Everything else is a direct REST write checked by
   `database.rules.json`.

---

## 1. Realtime Database layout

Conventions (all existing, from `json.dart`): money is **int piastres**; sets are `{id: true}`; lists
are maps keyed by id with a `position`; empty maps disappear, so readers treat missing as empty.
**All timestamps are ISO-8601 strings** (`toIso8601String()` in Dart, `new Date().toISOString()` on
the backend), because `PointsEntry.fromJson` does `DateTime.parse(json['at'] as String)`.

```text
users/{uid}                                   owner read/write only
  name: "Youssef Adel"
  email: "youssef@5rooga.test"
  role: "member" | "venueManager"             set at sign-up, never changes
  username: "youssef"                          3-20 of a-z 0-9 _, unique via usernames/
  photoUrl?: "https://res.cloudinary.com/<cloud>/image/upload/.../rooga/profiles/x.jpg"
  venueId?: "cafe-nile"                        managers only; set by the admin with venueManagers
  phone?: "01012345678"                        members (#31): Egyptian mobile, asked after sign-up;
                                               the manager of a venue they booked may read it
  diet?, favourites/{kind}: true               optional (Edit profile / Complete your profile)
  createdAt: "2026-11-15T18:02:11.000Z"
  inboxSeenAt?: "2026-12-06T10:00:00.000Z"     last "Mark all as read" (newest update's time)
  friends/{friendUid}: { name: "Sara" }        two-way, written by the backend on accept
  blocked/{otherUid}: { name }                 people I blocked (#11)
  fcmTokens/{token}: true                      phase 5 (the plan's path)

usernames/{name}: uid                         one account per username
friendRequests/{toUid}/{fromUid}: { name, username, at }   written by the backend

venueManagers/{venueId}: managerUid           set by the admin (no claiming in the app)
venueGuests/{venueId}/{uid}: outingId         NEW (#31): written by that venue's manager when the
                                               booking opens; valid only if uid joined (or
                                               organizes) that outing at that venue, didn't say no,
                                               and the venue accepted it (deposits, confirmed,
                                               billClosed); lets the manager read users/{uid}/phone
                                               while that outing is still in one of those steps

venues/{venueId}                              signed-in read; that venue's manager writes
  name, area, kind, needsPreorder, deposit (piastres)
  paymentPolicy: "none"|"deposit"|"full"      NEW (#28); missing = "deposit" if deposit > 0, else "none"
  lat: 30.0609, lng: 31.2234                  NEW (phase 2; doubles are fine, not money)
  photoUrl?                                   NEW, optional cover photo

menus/{venueId}/{dishId}                      signed-in read; that venue's manager writes
  name, price (whole EGP in piastres), section, description?, tags?, available, photoUrl?, position

outings/{outingId}                            id = client-generated push id (lib/services/push_id.dart)
  name, date?, organizerId, createdAt
  status: "vote"|"order"|"deposits"|"pendingVenue"|"rejected"|"confirmed"
          |"billClosed"|"settled"|"cancelled"
  venueId?: "cafe-nile"                       NEW top level, set with `venue`; used by rules + query
  venue?: { ...Venue.toFullJson(), id }       frozen copy incl. menu (existing decision)
  candidates/{venueId}: { ...Venue.toFullJson(), position }
  members/{uid}: { name, colorIndex, position }        organizer writes
  joined/{uid}: true      declined/{uid}: true          each member writes their own
  votes/{uid}: venueId
  orders/{uid}/{dishId}: qty      sharedOrders/{uid}/{dishId}: qty
  ordersConfirmed/{uid}: true
  depositsPaid/{uid}: true                    phase 3: the member; phase 4+: backend only (card),
                                              or the venue manager confirming an InstaPay deposit (#29)
  depositsPending/{uid}: true                 #29: the member sent their deposit by InstaPay
                                              (only while deposits); the manager confirms it
  prepay/{uid}: piastres                      #28 full payment: each going member's whole pre-order
                                              share, frozen by the venue manager's app on accept
                                              (only while pendingVenue); 0 = nothing to pay before
  paymentStatuses/{uid}: "cashPending"|"instapayPending"|"paidOnline"|"paidCash"|"paidInstapay"
                                              absent = notPaid
  payments/{uid}/{kind}: {...}                kind = "share" | "deposit"; backend only (§7.1)
  exceptionReasons/{uid}: "Birthday"     exceptionsNote?
  rejectReason?, tableLabel?, isLive?          venue manager
  served/{lineKey}: true                      phase 4 orders board; lineKey = "<uid>~<dishId>"
                                              or "shared~<uid>~<dishId>"
  closedBill?: {                              written once, with status billClosed (§2)
    closedAt, subtotal, service, vat, depositsPaid, leftToPay,
    shares/{uid}: { beforeDeposit, deposit, toPay, isException }
  }

userOutings/{uid}/{outingId}: true            "my outings" + invites index; owner reads

notifications/{uid}/{id}                      backend writes, owner reads (phase 5)
  { event, title, body, route, outingId, at }

loyalty/{uid}: { points: 316 }                backend writes, owner reads (rule from phase 1)
pointsHistory/{uid}/{id}: { points: 76 | -200, label, at (ISO string), outingId }
```

**Venue bookings index:** there is no fan-out node. The manager streams
`outings.json?orderBy="venueId"&equalTo="cafe-nile"` with `.indexOn: ["venueId"]` and a query-based
read rule that checks `venueManagers/{query.equalTo} == auth.uid` (the Lecture 7 pattern). This is a
deliberate change from the plan's `orderBy="venueManagerId"`: storing the manager's uid on every
outing goes stale if the admin links a different manager later, and a client could simply leave it out. Every rule
looks the manager up from `venueManagers/{venueId}` instead. Fallback if the Rules Playground rejects
the query rule: also store `venueManagerId` (validated against `venueManagers`) and query on that.

### 1.1 Model changes (how the existing `toJson` shapes map)

- **`Outing`** (P3-T3):
  - Replace the stored `stage` field with `final OutingStatus status`; `OutingStage get stage` is
    derived (§2). `fromJson` reads `status` and falls back to the old `stage` key
    (`booked`/`bill` → `confirmed`, otherwise the same name), so old JSON and `json_test` keep working.
    The four `FakeData` outings change `stage:` to `status:` (same meaning; **`fridayDinner` stays
    `deposits`**, see §2.3).
  - New fields: `venueId` (falls back to `venue.id`), `rejectReason`, `createdAt`, `served`
    (`Set<String>`), `ClosedBill? closedBill` (P4; **not** `bill`, because `Bill get bill` already
    exists and is used by `PaymentsProvider.myShare`, `bill_screen.dart:29`, `stage_cards.dart:445`,
    `booking_detail_screen.dart:225`).
  - `Set<String>? joinedIds, declinedIds` read from the full `joined`/`declined` maps (null in demo
    fixtures). `hasJoined` and `declined` stay as they are. New `goingIds`: in demo, all members
    except the current user if he declined; in live, `organizer ∪ joinedIds − declinedIds`.
    `Bill.personIds`, the counts on screen ("2 of 3 ordered") and the organizer's "Close orders" /
    "Confirm booking" use `goingIds`, so a pending or declined invitee never gets a share. Every
    fixture member counts as going, so the reference bill is unchanged.
    **Changed after the phase 3 review:** the automatic "write, re-read, advance" of the order and
    deposit steps waits for `awaitedIds` (live: `members − declinedIds`, demo: `goingIds`), so a
    pending invitee *does* hold up the automatic step. Otherwise the organizer's own order and
    deposit finished both steps before any friend opened the invite, and late joiners could never
    order or pay a deposit (`depositsPaid` is only writable while `deposits`). The organizer can
    still move on once everyone going is done (`closeOrders()`, live `confirmBooking()`), which is
    also the retry when an advance failed after the last write landed. Declining runs the advance
    check too (for the deposit step only until phase 4; from then the final rules let only the
    organizer and the backend move `deposits` on, §9).
  - `member(id)` gets an `orElse` fallback (`Member(id, name: 'Someone', colorIndex: 0)`), so a removed
    or unknown id never throws `StateError`.
  - `toJson()` is used **only to create** an outing (one multi-path PATCH, §4.3). It now writes
    `status`, `venueId` and `createdAt`, and never writes `payments`, `closedBill`, `served` or empty
    sets. Every later change is a path map from `lib/services/outing_writes.dart`.
  - `date` stays a local ISO string without a zone, as today (everyone is in Cairo).
- **`AppUser`** becomes the one user class; **`CurrentUser` in `user_provider.dart` is deleted**.
  `AppUser` drops `points` (moves to `loyalty/{uid}`) and gains `email`, `username` and
  `String get firstName`. `UserProvider` exposes `user` (AppUser), `points` (int) and `friends`.
  Update `test/models/json_test.dart:84-90` (no `points` in the round trip).
- **`Venue`**: add `double? lat, lng` and `String? photoUrl` to the constructor, `fromJson`, `toJson`
  **and `copyWith`** (today `copyWith` copies only `needsPreorder`, `deposit` and `menu`, so
  `setDeposit` would drop the new fields before the write). Add `int get priceLevel` (1-3, from the
  average menu price, or the deposit when there is no menu).
- **`MenuItem.toJson`** writes `photoUrl` only when `photoPath` starts with `https://`. A local file
  path never leaves the phone (it would also fail the rules).
- **`PointsEntry`**: doc comment path becomes `pointsHistory/{uid}/{id}`. Shape unchanged.
- New models, one file each: `Session` (`models/session.dart`), `ClosedBill` (`models/closed_bill.dart`,
  `fromSplit(BillSplit)`), `AppNotification` (`models/app_notification.dart`, P5).

---

## 2. Outing status model

The plan's `planning` is stored as its three real steps, because the UI already shows them apart.

| `status` (stored) | Plan's name | `stage` getter | Shown as (chip always has text) |
|---|---|---|---|
| `vote` | planning | vote | Voting |
| `order` | planning | order | Ordering |
| `deposits` | planning | deposits | Deposits |
| `pendingVenue` | pendingVenue | booked | "Waiting for Café Nile" (new `ChipStatus.waiting`, warningContainer) |
| `rejected` | rejected | booked | "Not accepted" + reason (new `ChipStatus.notAccepted`, surfaceContainer, error text) |
| `confirmed` | confirmed | booked | Booked (existing) |
| `billClosed` | billClosed | bill | Bill open (existing `billOpen`) |
| `settled` | settled | bill | Settled (new `ChipStatus.settled`, successContainer) |
| `cancelled` | (new) | booked | Cancelled (new `ChipStatus.cancelled`, surfaceContainer). Hidden from Home and todos |

`Outing.stages` and `nextStage` are unchanged. `BookedCard` shows its waiting / not-accepted variant
by `status`.

**Every venue has a manager** (the admin makes manager accounts and links them in
`venueManagers`), so planning always ends in `pendingVenue` and the manager accepts or rejects. A
request for a time outside the venue's working hours is rejected by the server at once
(`backend/lib/hours.js`, reason "Outside working hours").

### 2.1 Transitions and who may make them

The rules enforce **who** and **from which status**; the app enforces **when** (rules can't count
members).

| From → To | Who | Code |
|---|---|---|
| (new) → vote / order / pendingVenue | organizer | `create()`; more than one place → `vote`, otherwise the place's first step |
| vote → order / pendingVenue | organizer | `closeVote()` writes `venue`, `venueId`, `status` in one PATCH |
| order → pendingVenue | any member: whoever completes the last order | `confirmMyOrder()`: write own order, re-read, advance |
| pendingVenue → deposits (venue takes a deposit) / confirmed (+ optional `tableLabel`) | venue manager | `acceptBooking()` |
| deposits → confirmed | the backend after the last awaited deposit (transaction in `/api/payments/online`, `allDepositsPaid` over `awaitedIds`), or the **organizer** once everyone going has paid ("Confirm booking", also the retry). Ordinary members can't. | `payMyDeposit()`, `confirmBooking()` |
| pendingVenue → rejected (+ `rejectReason`, required) | venue manager | `rejectBooking()` |
| rejected → pendingVenue (clears `rejectReason`) | organizer ("Ask again", usually after changing the date) | `askAgain()` |
| vote … confirmed, rejected → cancelled | organizer ("Cancel outing" in Edit outing) | `cancel()` |
| confirmed → billClosed (+ `closedBill`, same PATCH) | organizer | `closeBill()` |
| billClosed → settled | backend after the last card share (Paymob webhook → `payOnline`); venue manager (or organizer, no manager) after the last cash or InstaPay confirmation. **Never an ordinary member.** | `payments/online.js`, `confirmCash()` |
| any → same value | any member or the manager | idempotent re-advance |

Payment status per member: absent/notPaid → `cashPending` or `instapayPending` (the member, only
while `billClosed`); `cashPending` → `paidCash` and `instapayPending` → `paidInstapay` (the venue
manager); notPaid → `paidOnline` (backend only). A member with `toPay == 0` (exception, or deposit covers it) counts as settled.

Other locks: `closedBill` can only be written in the same PATCH that moves `confirmed → billClosed`,
so the organizer can't rewrite shares after anyone paid (the backend trusts this snapshot).
Exceptions, name and date are locked from `billClosed` on. `rejectReason` can only be cleared by the
organizer while the outing is `rejected`; the UI also ignores it unless `status == rejected`.

### 2.2 Demo mode

Demo follows the same transitions in memory, with one difference: there is no real venue to
answer, so the booking request is accepted at once (on to `deposits`, or `confirmed` when the venue
takes no deposit), just as fake friends reply at once today. Nobody pays before the venue accepts
(change #20), in the demo and live. This keeps `outings_test.dart:115-120` and
`new_outing_flow_test.dart:104` unchanged. **In live mode the button is shown too** (changed after the
phase 3 review, see §1): once everyone going has paid, the organizer sees it (and a "Confirm the
booking" to-do) and it runs live `confirmBooking()` → `deposits → confirmed` (the venue has
already accepted). Normally the last awaited deposit advances by itself; the button is the way on
when invitees never answer, and the retry when an advance failed. **Do not hide it in live mode**:
an outing with an unanswered invitee could then never leave `deposits`. The order step works the
same way with "Close orders" (`closeOrders()`), plus an organizer to-do "Close the orders" and a
member hint "Waiting for {organizer} to close the orders". Accept/Reject on the venue side are tested with a **test-local**
`pendingVenue` fixture (`test/fixtures/outings.dart`). **`FakeData.outings` stays exactly the four
outings it has**: Home ordering, the todo counts, and the `venue_test` bookings badge all
depend on it.

### 2.3 When payments are open

`PaymentsProvider.canPay(outingId)` is `true` in demo (today's behaviour) and
`status == billClosed` in live mode (built in phase 3 after the review, as
`OutingsProvider.paymentsOpen(outing)`, because live confirmed outings with a bill exist from phase 3:
until then paying and the manager's "Confirm cash" only changed memory and the next stream event undid
them. `setMyPayment`, `confirmCash` and `PaymentsProvider.pay` do nothing while it is false; the panel
shows the waiting text and the manager sees "Cash pending" without the button). `FakeData.fridayDinner` stays at `status: deposits` with its
reference payments, so these keep passing untouched: `tabs_test:15` ("Pay your deposit for Friday
dinner"), `outing_screen_test` ("Pay my deposit", "Step 2 of 4, Deposits", "My share drops by my
deposit"), `home_screen_test:56`, `bill_screen_test` and the home online-pay test. In live mode, before
the bill closes, the payment panel shows "Waiting for {organizer} to close the bill" and the organizer
sees a "Close the bill" card. `myShare` uses `closedBill.shares[uid].toPay` when a snapshot exists,
otherwise today's `splitBill(o.bill)`.

---

## 3. Finding and inviting friends

No contacts permission, no email search (that would expose emails). Each member picks a unique
**username** at sign-up (`users/{uid}/username` + `usernames/{username}: uid`, one root PATCH; the
rule `!data.exists()` rejects a taken name).

- **Add a friend** (Profile > Friends, or the pickers): type a username. `UserProvider.findPerson`
  reads `usernames/{name}` and shows the person: "Send request", "Request sent", "Already your
  friend", or "Sent you a request" (then accept it on Friends). Someone who blocked you doesn't show.
- Requests and acceptances go through the backend (`/api/friends/request`, `/api/friends/accept`):
  it writes `friendRequests/{to}/{from}`, then on accept `users/{a}/friends/{b}` on **both** sides,
  plus a notification and push that open `/friends`.
- **Friends** (`/friends`): the list (Remove / Block, via `/api/friends/remove`), requests to Accept /
  Decline, and blocked people to Unblock.
- `NewOutingScreen` and `EditOutingSheet` read `context.watch<UserProvider>().friends` instead of
  `FakeData.friends` (demo: `FakeData.friends`). Colour index = position in the outing, as today.
- **Invite** = one organizer PATCH `{outings/{oid}/members/{uid}, userOutings/{uid}/{oid}: true}`,
  then (phase 5) `/api/notify invited`. The invitee's `userOutings` stream fires, the outing loads and
  shows as an invite. Join/decline write `joined/{uid}` / `declined/{uid}`.

---

## 4. Fake vs real

### 4.1 `Services` (`lib/services/services.dart`)

```dart
class Services {
  const Services({this.db, this.auth, this.users, this.venues, this.outings,
      this.backend, this.cloudinary, this.cache, this.location});
  const Services.demo() : this();
  factory Services.fromEnv({LocalCache? cache});   // builds what .env allows

  final DbApi? db;              // Env.hasDatabase
  final AuthApi? auth;          // FIREBASE_API_KEY set
  final UsersApi? users;        // all three built on the same db
  final VenuesApi? venues;
  final OutingsApi? outings;    // phase 3
  final BackendApi? backend;    // BACKEND_URL set (phase 4)
  final CloudinaryApi? cloudinary;  // CLOUDINARY_* set
  final LocalCache? cache;      // Hive, opened in main()
  final LocationService? location;

  /// Live only when both the database and Auth are configured.
  bool get isDemo => db == null || auth == null;
  void setToken(String? t) { db?.token = t; backend?.token = t; }
}
```

`fromEnv` returns the demo (no services except `location`, so "Near me" works in the demo too)
unless both `DATABASE_URL` and `FIREBASE_API_KEY` are set. Missing
optional parts degrade: no `BACKEND_URL` hides online pay and AI (cash still works); no Cloudinary
hides the photo buttons with a one-line note. `services.outings` stays null until phase 3, so in
phases 1-2 a live build shows real accounts and venues but the fake outings.

`PushService` and `ReminderService` (phase 5) are created only in live mode and stay null in demo and
tests. The only "fake classes" are in `test/`.

### 4.2 Where it is chosen

`main()`: `Env.load()` → `LocalCache.open()` (live only) → `Services.fromEnv(cache)` →
`AuthProvider(services)` → `await auth.restore()` (3 s cap) → pick `initialRoute` → `runApp(FiveRoogaApp(
services: services, auth: auth, initialRoute: ...))`.

`AppProviders` gains `services` (default `Services.demo()`) and `auth` (default **`AuthProvider.demo()`**,
signed in as Youssef). Its existing overrides (`settings`, `user`, `outings`, `venues`, `clock`) stay,
so `pumpRoute` and `pumpThemed` in `test/helpers.dart` work unchanged.

```text
MultiProvider
  Provider<Services>.value
  ChangeNotifierProvider<AuthProvider>.value
  ChangeNotifierProxyProvider<AuthProvider, UserProvider>          update: u!..useSession(auth.session)
  ChangeNotifierProxyProvider<AuthProvider, VenuesProvider>        update: v!..useSession(auth.session)
  ChangeNotifierProxyProvider2<AuthProvider, UserProvider, OutingsProvider>
                                                        update: o!..useSession(auth.session, me: user.asMember)
  ChangeNotifierProxyProvider2<OutingsProvider, UserProvider, PaymentsProvider>   (exists; + backend)
  ChangeNotifierProxyProvider<AuthProvider, NotificationsProvider> (phase 5)
  Provider<Clock>.value                                 (exists)
```

**`useSession(Session? s)` never notifies during build.** It stores the new session synchronously
(no `notifyListeners`), and if the uid changed it schedules the clear / load / stream start with
`Future.microtask(...)`. Same uid (e.g. a token refresh, or the demo session) → nothing happens.
Otherwise provider throws "markNeedsBuild called during build" on sign-in and sign-out.
`VenuesProvider.load()` therefore runs after a session exists, not at app start as `_venuesFromEnv`
does today: with phase-1 rules, venue reads need auth.

### 4.3 How a provider uses its service

Every mutating method keeps its current synchronous shape:

1. Apply the change in memory (existing `copyWith` code) and `notifyListeners()`.
2. If live: build the path map (`OutingWrites.vote(oid, uid, venueId)` →
   `{'outings/$oid/votes/$uid': venueId}`) and call `db.update(map)` (`PATCH {base}/.json`, atomic,
   rules checked on every path), not awaited by the screen.
3. On failure: re-fetch that outing (or venue), set `lastError` ("Couldn't save your vote. Check your
   connection."), notify. `ErrorSnackListener` (a widget under `MaterialApp.builder`, using the global
   `messengerKey`) shows it once.
4. Where a status may advance: after the write succeeds, re-read the outing and write the next status
   if complete (§2.1).

Fake friend replies (`_enterStage`) run only in demo. In live mode `create()` takes the organizer
from the session (`me`), not `FakeData.youssef`.

**Create** is one atomic root PATCH, with an id from `push_id.dart` (Firebase's 20-character
time-ordered algorithm), so `create()` can still return its id synchronously:
`{'outings/$id': outing.toJson(), 'userOutings/$me/$id': true, 'userOutings/$f/$id': true, ...}`.
No half-created outings.

**Manager side.** A manager's outings are parsed with the manager's uid as `currentUserId`, so
`hasJoined` is false. They live in a separate `_bookings` map: `upcoming`, `invites` and `todos`
never see them; `bookingsAt(venueId)` reads `_bookings` in live mode (and `_outings` in demo, as
today); `byId`/`tryById` search both.

### 4.4 Methods that become `Future`s (and the screens that change)

| Method | Why | Screen change |
|---|---|---|
| `PaymentsProvider.pay` → `Future<PaymentQuote>` (P4-T7) | online pay waits for the backend | `payment_panel.dart:213` awaits; busy state; error SnackBar |
| `OutingsProvider.payMyDeposit` → `Future<void>` (P4-T7) | deposit goes through the backend | `stage_cards.dart` deposit sheet awaits |
| `closeBill`, `acceptBooking`, `rejectBooking` → `Future<void>` (new) | user must see it worked | new buttons await with a busy state |
| `UserProvider.addFriend`, `setPhoto`, `AuthProvider.*` | need a result | new screens only |

Unchanged: `OutingsProvider.create` still returns `String` (local push id); `VenuesProvider.removeMenuItem`
still returns the `int` index for Undo (the delete is written in the background). Demo implementations
of the new Futures complete synchronously, so existing tests only need `await tester.pumpAndSettle()`
they already have.

### 4.5 Tests never touch the network

- HTTP services: `MockClient` (and `MockClient.streaming` for SSE).
- Live provider tests: a test-only `OutingsApi` subclass that returns `StreamController` streams.
- Hive: `Hive.init(tempDir)`. Prefs: `SharedPreferences.setMockInitialValues`.
- Backend: `node --test` on pure functions only.

---

## 5. Auth

**`lib/services/auth_api.dart`** (Firebase Auth REST, `?key=FIREBASE_API_KEY`):
- `signUp(email, pw)`: `POST https://identitytoolkit.googleapis.com/v1/accounts:signUp`,
  `{email, password, returnSecureToken: true}`.
- `signIn(email, pw)`: `POST .../v1/accounts:signInWithPassword`, same body.
- `refresh(refreshToken)`: `POST https://securetoken.googleapis.com/v1/token`, form body
  `grant_type=refresh_token&refresh_token=...`; response fields `id_token`, `refresh_token`,
  `expires_in`, `user_id` (snake_case, unlike sign-in's `idToken`, `localId`, `expiresIn`).
- `changePassword(idToken, newPw)` (change #22): `POST .../v1/accounts:update`,
  `{idToken, password, returnSecureToken: true}`. `AuthProvider.changePassword` first signs in
  again with the current password (a wrong one → "Your current password is wrong."), uses that
  fresh token for the update, and keeps the new tokens Firebase returns in the saved session.
  Profile → Account → Change password (members) and Venue settings (managers) open the sheet
  (`widgets/change_password_sheet.dart`); "Forgot password?" stays on the sign-in page.
- Errors → `AuthException(code)`, code = `error.message` up to the first space or colon
  (`"WEAK_PASSWORD : Password should be..."` → `WEAK_PASSWORD`). Messages:
  `EMAIL_EXISTS` "That email already has an account. Sign in instead." · `WEAK_PASSWORD` "Use at least
  6 characters." · `INVALID_LOGIN_CREDENTIALS` "Wrong email or password." · `INVALID_EMAIL` (field
  error) · `TOO_MANY_ATTEMPTS_TRY_LATER` "Too many tries. Wait a minute." · `SocketException` "No
  internet connection."
- `Session {uid, email, idToken, refreshToken, expiresAt, role, venueId?}` with `toJson`/`fromJson`.

**`lib/providers/auth_provider.dart`:**
- `restore()`: read the `session` JSON from SharedPreferences; if it expires within 5 minutes,
  refresh. A refresh rejected with `INVALID_REFRESH_TOKEN`, `TOKEN_EXPIRED` or `USER_NOT_FOUND` signs
  out. **A network failure never signs out**: the session stays, cached data shows, and the next call
  retries.
- `signUp({name, email, password, role})`: Auth sign-up, then `UsersApi.createProfile` (one root PATCH:
  `users/{uid}` + `usernames/{username}`), save session. If the profile write fails (offline),
  `needsProfile` is true and the same form's name/role step shows. `needsProfile` is not saved:
  `syncProfile()` (below) finds `users/{uid}` missing again after a restart. While it is true,
  `guardRoute` sends every page to `/auth/form`, whose profile step has no Back (only Sign out).
  `completeProfile` GETs `users/{uid}` first and keeps a profile that is already there (a write
  whose answer was lost), so the role and username are never written twice.
- `syncProfile()`: GET `users/{uid}`; the session takes `role` and `venueId` from it (saved, notify
  only on a change), or `needsProfile` when it is missing. Never throws (offline keeps the session).
  main() runs it right after `restore()`, inside the same 3 s cap. 
- `signIn`: Auth sign-in, then GET `users/{uid}` for `role` and `venueId`, save.
- `refreshIfNeeded({bool force = false})`: single-flight (concurrent callers share one Future). A
  `Timer` fires at `expiresAt − 5 min`; the lifecycle watcher calls it on resume; `DbApi` calls it
  once on a 401 (`onUnauthorized` callback) and retries the request once. Every new token →
  `services.setToken(idToken)`. A refresh does **not** notify listeners (same uid, nothing to rebuild).
- `signOut()`: (phase 5) delete `users/{uid}/fcmTokens/{token}` while the token still works, cancel
  reminders, cancel the timer, remove the prefs entry, `services.setToken(null)`, set the session to
  null and notify → the proxies clear every data provider.
- `SessionRedirect` (in `router.dart`, wrapped around FiveRoogaApp's MaterialApp with a navigator key and a
  `PageObserver`): after any AuthProvider change it waits for the frame (so screens that navigate
  themselves go first), then, if `guardRoute(topPageName)` no longer allows the top page, opens the
  page it picks with `pushNamedAndRemoveUntil`. This covers a refused refresh (→ `/auth`), a restore
  that finishes after the 3 s cap, and `syncProfile` finding a missing profile or a venue.
- `AuthProvider.demo()`: `isDemo == true`, `isSignedIn == true`, uid `youssef`. Uses the existing
  `Clock` for testable times.

Session storage is plain SharedPreferences, as the plan says; the report notes that
`flutter_secure_storage` would be the production choice.

**Screens.** `AuthFormScreen` (`/auth`, `lib/screens/welcome/auth_form_screen.dart`) shows only
**Sign in** (email, password, Forgot password?); the link "Don't have an account? Create new account"
at the end of the card opens `SignUpScreen` (`/sign-up`, `sign_up_screen.dart`), which makes a
**member** account (name, username with availability, email, password + confirm) and links back with
"Already have an account? Sign in". Shared pieces are in `auth_widgets.dart`. Managers
can't sign up: the admin makes their account and links it to the venue (`venueManagers/{venueId}` and
`users/{uid}/venueId`, see `tool/`). In the demo the screen shows "Try the demo" buttons instead.

**Complete your profile (#31).** `CompleteProfileScreen` (`/complete-profile`,
`complete_profile_screen.dart`) comes right after sign-up: the mobile (required, Egyptian
`01[0125]` + 8 digits, `AppUser.mobilePattern`), photo, favourite places and dietary notes
(optional). `AuthProvider.needsMobile` is true for a member whose profile has no valid mobile (set
by `signUp`, `signIn`, `completeProfile` and `syncProfile`, so older members are asked once too);
`saveMobile` PATCHes `users/{uid}` and clears it. The page has no Back, only Sign out. The
manager's booking detail lists the guests with their mobile and a **Call** button (`tel:` via
`url_launcher`); `UsersApi.guestPhone` writes `venueGuests/{venueId}/{uid}` first, then reads
`users/{uid}/phone`.

**Route guards.** `onGenerateRoute(RouteSettings s, {AuthProvider? auth})`. With `auth == null` or a
demo session there are no guards. `guardRoute`:

| Situation | Page opened |
|---|---|
| signed out, route `/sign-up` | `/sign-up` |
| signed out (any other route), or the profile step still open | `/auth` |
| member without a valid mobile (`needsMobile`) | `/complete-profile` |
| signed in, route `/auth`, `/sign-up` or `/complete-profile` | role home (`/` or `/manage`) |
| `/manage*` and not a manager | `/` |
| member-only route opened by a manager | `/manage` |

Startup route: signed out → `/auth`; manager → `/manage`; member → `/`.

**Logout.** Profile and Venue settings: `await auth.signOut()` then
`Navigator.pushNamedAndRemoveUntil(context, Routes.auth, (_) => false)`. This deviates from the plan's
`pushReplacementNamed` on purpose: logging out from a pushed page would otherwise leave pages below.

---

## 6. Live data

### 6.1 SSE in `DbApi` (P3-T1, the first task of phase 3)

- `url(path, {query})` merges the query with `auth` (today `uri.replace(queryParameters: {'auth': ...})`
  would drop `orderBy`/`equalTo`). `orderBy` and `equalTo` values are JSON-quoted:
  `orderBy="venueId"&equalTo="cafe-nile"`.
- `Stream<DbEvent> events(path, {query})`: `http.Request('GET', url)` with
  `Accept: text/event-stream`, sent with `client.send` (redirects followed by the client). Bytes →
  `utf8.decoder` → `LineSplitter`; `event:` and `data:` lines collect until a blank line.
- `lib/services/db_stream.dart` (pure, unit-tested):
  - `put {path, data}`: replace the value at `path` (`/` = whole tree); `null` deletes.
  - `patch {path, data}`: each key of `data` is a **relative path that may contain `/`**; set each one
    under `path`; `null` deletes.
  - `keep-alive`: ignored (resets the watchdog).
  - `auth_revoked`: throw `AuthRevoked` → caller refreshes the token and reconnects.
  - `cancel`: rules now deny the read (e.g. removed from the outing). **Terminal**: throw
    `DbReadDenied`; no retry loop.
  - Non-200 response: `DbException` like `get`.

### 6.2 `watchPath` (P3-T2, `lib/services/live_value.dart`)

```dart
Stream<Object?> watchPath(DbApi db, String path, {
  Map<String, String> query = const {},
  required Future<void> Function({bool force}) refreshToken,
  Duration pollEvery = const Duration(seconds: 5),
  Duration Function(int failures) backoff = defaultBackoff,   // 1, 2, 4, 8 … 30 s; zero in tests
});
```

A single-subscription stream that yields the whole JSON tree after every event. It reconnects on
done / error with backoff; on `AuthRevoked` it calls `refreshToken(force: true)` and reconnects at once;
on `DbReadDenied` it emits the error and stops. After **3 failed connects in a row** it switches to
**polling** (`GET` every 5 s) and tries SSE again every 60 s; callers can't tell the difference. A new
connection always starts with a full `put /`, so nothing is ever missed. The constant
`const useLiveStream = true;` forces polling everywhere (demo emergency switch).

### 6.3 Who streams what

| Who | Streams |
|---|---|
| Member | `userOutings/{uid}` (index) + one `outings/{id}` per outing that isn't `settled`/`cancelled` (cap 10, newest first; older ones are fetched once) |
| Manager | one query `outings?orderBy="venueId"&equalTo="{venueId}"` into `_bookings` |
| Both (P5) | none extra: notifications are fetched on resume, on a foreground push and when the Notifications screen opens |

`OutingsProvider` owns the subscriptions (`Map<String, StreamSubscription>`): ids that appear in the
index get a stream, ids that disappear are cancelled, each event replaces that outing and notifies.
`DbReadDenied` removes the outing and shows "You're no longer in this outing". At most ~11 sockets per
phone, well inside Spark's 100 connections for three demo devices.

### 6.4 StreamProvider (the plan's lecture checkbox)

A thin, screen-scoped wrapper keeps `OutingsProvider` the one source of truth:

```dart
// lib/widgets/live_outing.dart
class LiveOuting extends StatelessWidget {
  const LiveOuting({super.key, required this.outingId, required this.builder});
  final String outingId;
  final WidgetBuilder builder;
  @override
  Widget build(BuildContext context) => StreamProvider<Outing?>(
    create: (c) => c.read<OutingsProvider>().watch(outingId),
    initialData: context.read<OutingsProvider>().tryById(outingId),
    catchError: (_, _) => null,
    builder: (context, _) => context.watch<Outing?>() == null
        ? const _LoadingOrGone()          // spinner, or "This outing is no longer available"
        : builder(context),
  );
}
```

`OutingsProvider.watch(id)` returns a broadcast stream fed by the provider's existing subscription
(it starts one with `_ensureWatching(id)` if the outing isn't streamed yet, e.g. opened from a push
before it loaded; it also calls `fetch(id)`). In demo it yields the current outing and then every
local change. `OutingScreen`, `BillScreen`, `MenuScreen` and `BookingDetailScreen` wrap their body in
`LiveOuting`, so their inner widgets can keep calling `byId` safely (as built, it also checks
`tryById` on the provider, so a removal never reaches the page before the stream's next value; the
spinner shows while `OutingsProvider.isFetching(id)`, then "no longer available" with "Try again" in
live mode). `VenueShell` wraps its body in
`StreamProvider<List<Outing>>(create: (c) => c.read<OutingsProvider>().bookingsStream, ...)`; the
phase-4 orders board inside `BookingDetailScreen` runs under the same `LiveOuting`.

### 6.5 Lifecycle (Lecture 4)

`LifecycleWatcher` (`lib/widgets/lifecycle_watcher.dart`, `StatefulWidget` + `WidgetsBindingObserver`)
wraps `MaterialApp`: `paused` → `outings.pauseLive()` (cancel every subscription); `resumed` →
`await auth.refreshIfNeeded()` → `outings.resumeLive()` → `venues.refreshIfStale()` (10 min) →
(P5) `notifications.load()`.

---

## 7. Backend (Vercel) contracts

**Card payments go through Paymob in TEST MODE (change #19).** The bill offers Card · InstaPay ·
Cash (`PaymentMethod.online` is "Card"). Card: the app calls `POST /api/payments/paymob/start`
(same checks as §7.1), opens the returned Unified Checkout URL with `url_launcher`, and
`PaymentsProvider` shows "Waiting for the payment…" until the live outing shows `paidOnline` (or the
deposit paid); then it applies the points it quoted. Paymob's "transaction processed" callback
(`POST /api/payments/paymob/webhook`, HMAC-SHA512 with `PAYMOB_HMAC_SECRET`, once per transaction
id in `paymobTransactions/{id}`) records the payment with §7.1's `payOnline()`. The webhook reads
what was paid (outing, member, kind, points used) from `paymobOrders/{Paymob order id}`, saved by
`/start`, because the signed `order.id` is trusted and `merchant_order_id` is not. If the backend
answers `PAYMOB_NOT_SET_UP`, the app turns card off (Card is greyed out; deposits are sent by
InstaPay). Paymob gets the member's mobile in the international `+20…` format. The simulated
`/api/payments/online` itself answers 410. InstaPay has no API: the member marks
`instapayPending`, the venue confirms it like cash (`paidInstapay`), and the venue's optional
`venues/{id}/instapay` address is shown on the bill. Points are for card payments only. Demo mode
keeps a fake, instant card payment.

**Choose how to pay first (change #29).** Whenever a payment is due, the Pay button opens "How do
you want to pay?" (`lib/widgets/pay_method_sheet.dart`) and then the matching step: Card (the
confirmation, then Paymob), InstaPay (the venue's address, "Yes, I sent it") or Cash at the venue.
Cash is offered only for the final bill: nothing is paid before the booking at a "Pay at the venue"
venue. A deposit or full prepayment sent by InstaPay is saved at `depositsPending/{uid}`; the
venue's manager taps **Confirm InstaPay** on the booking, which writes `depositsPaid/{uid}` and
removes the pending mark, and after the last deposit moves the outing `deposits → confirmed`
(the rules allow the manager that move). **Not received** removes the pending mark instead, so
the member can pay again. Sending it tells the manager (event `cashPending`). The backend's
`/start` refuses a card deposit that is already pending by InstaPay (409 `ALREADY_PAID`); a card
page opened before still counts when Paymob says it was paid, and the webhook then removes the
pending mark. When the venue accepts at a full-payment venue, its app freezes `prepay` from a
fresh read of the outing, not from its own copy.

Shared files in `backend/`:

| File | Does |
|---|---|
| `lib/firebaseAdmin.js` | `initializeApp({credential: cert(JSON.parse(FIREBASE_SERVICE_ACCOUNT)), databaseURL: DATABASE_URL})` once (`getApps().length` guard); exports `db`, `messaging`, `ServerValue`; `requireUser(req)` reads `Authorization: Bearer <idToken>`, `getAuth().verifyIdToken`, returns the uid or throws 401 |
| `lib/http.js` | `handle(fn)`: POST only (405), JSON body, errors as `{ "error": "CODE", "message": "..." }` |
| `lib/points.js` | port of `points.dart`: `pointsEarned(piastres) = floor(piastres / 1000)`; `discountFor(points) = points / 100 * 1000`; `redeemable(share, balance)` |
| `lib/outingFlow.js` | `goingIds(outing)`, `awaitedIds(outing)` (members − declined, like `Outing.awaitedIds`), `allDepositsPaid(outing)` (**over `awaitedIds`**, so a pending invitee holds the automatic step up, as in the app), `allSettled(outing)` |
| `lib/gemini.js` | `askJson(prompt, schema)` with `@google/genai`, models `GEMINI_MODEL` (if set) and the model that answered last, then the best "flash" models from `models.list` (read once; `gemini-flash-latest` and `gemini-2.5-flash(-lite)` only if the list can't be read), with thinking off or minimal, 12 s per model; remembers 404 models (skipped), 429 models (rest 60 s) and refused thinking settings; plain messages (503 `AI_BUSY`, 504 `AI_TIMEOUT`, 502 `AI_NO_MODEL` / `AI_FAILED`), the models tried go to the log, `responseMimeType: "application/json"`, `responseSchema`, `temperature: 0`, 25 s timeout (Vercel `maxDuration` 30 s in `backend/vercel.json`) |
| `lib/notify.js` | event table, recipients, inbox writes, FCM send, dead-token cleanup |
| `test/*.test.js` | `node --test`, pure functions only |

npm dependencies: `firebase-admin`, `@google/genai`. Status codes: 400 bad input, 401 bad token,
403 not allowed, 404 not found, 409 wrong state / already paid / not enough points, 422 amount
mismatch, 502/504 AI failed. App side: `lib/services/backend_api.dart` (takes an `http.Client`, adds the
Bearer token, 15 s timeout for payments because of cold starts, 10 s for AI; maps errors to
`BackendException(code, message)`). `main()` fires `GET /api/health` at launch (fire and forget) to
warm the function.

### 7.1 `POST /api/payments/online` (P4-T6)

```json
// request
{ "outingId": "-Nx1", "kind": "share", "amount": 76000, "pointsUsed": 200 }
{ "outingId": "-Nx1", "kind": "deposit", "amount": 20000, "pointsUsed": 0 }
// 200
{ "ok": true, "status": "paidOnline", "amount": 76000, "pointsUsed": 200, "pointsEarned": 76,
  "balance": 116, "outingStatus": "billClosed" }
// 422
{ "error": "AMOUNT_MISMATCH", "message": "Your share changed.", "expectedAmount": 77000 }
```

Steps:
1. `requireUser` → uid. Read `outings/{id}`. Caller must be a going member (403 `NOT_A_MEMBER`).
2. Expected amount.
   - `share`: `status == billClosed`; no `paymentStatuses/{uid}`; `share = closedBill.shares[uid].toPay`
     (> 0); `pointsUsed % 100 == 0`, `pointsUsed <= redeemable(share, balance)`;
     `amount == share − discountFor(pointsUsed)`.
   - `deposit`: `status == deposits`; not in `depositsPaid`; `pointsUsed == 0`;
     `amount` = what is due before the booking by the venue's `paymentPolicy` (#28, outing's frozen
     venue copy): `deposit` → `venue.deposit`; `full` (needs a pre-order) → `prepay[uid]`, after
     checking that `prepay` adds up to the pre-order total of those members (items + service +
     VAT, each rounded to whole EGP; else 409 `BAD_PREPAY`); `none` → 409 `NOTHING_TO_PAY`. At a
     full-payment venue, `allDepositsPaid` counts a member with `prepay` 0 (or none) as paid.
3. **One atomic multi-path update** (as in the plan): share → `paymentStatuses/{uid} = "paidOnline"`,
   deposit → `depositsPaid/{uid} = true`; `pointsHistory/{uid}/{outingId}_{kind}` = `{points: earned,
   label: outing name, outingId, at: ISO}` and, if points were used, `pointsHistory/{uid}/{outingId}_{kind}_discount`
   = `{points: −pointsUsed, label: "<name> discount", ...}`; `loyalty/{uid}/points` =
   `ServerValue.increment(earned − pointsUsed)`. Paying again is refused by step 2 (`ALREADY_PAID`).
4. **Advance after the write**: re-read the outing, then a transaction on `status`:
   deposit and `allDepositsPaid` (every member in `awaitedIds` has paid) → `deposits → confirmed`
   (the venue accepted before the deposits opened, change #20). When invitees never answer, the organizer moves on with
   "Confirm booking" (a client status write the final rules keep for the organizer only, §9);
   share and `allSettled` → `billClosed → settled` (and `isLive: false`). The transaction aborts if the
   status already moved, so two last payers can't get it stuck or double-advance.
5. If the transaction committed and the outing is `settled`: notify in-process (`settled`, §7.4).
   The booking request is sent by the app when the outing reaches `pendingVenue` (before anyone pays).

Reference test (`node --test`): share 780 EGP, balance 240, 200 points → pay 760 EGP, earn 76,
balance 116. Deposits earn points too (online payments, CLAUDE.md rule).

Known limitation (report): two payments by the same member at the very same moment could both pass
the balance check; acceptable for a simulated course-project payment.

Known limitation (report): the backend trusts the `closedBill` snapshot computed by the organizer's
app with `bill_split.dart` (rules make it organizer-only and write-once). It sanity-checks it: the `toPay` values sum to
`leftToPay` (a share can be negative: someone who pays 0 after paying a deposit gets it back). Re-implementing the split in JS would duplicate
the core logic.

Client (`PaymentsProvider.pay`, now async): the button is disabled while the request runs; on a
timeout it shows "Try again" (if it did go through, the live outing shows "Paid" and a retry gets
`ALREADY_PAID`); on 422 it re-quotes and shows "Your share changed. Check the new amount."
Points update from `balance`. **Cash is not a backend call**: the member PATCHes
`paymentStatuses/{uid}: cashPending`, the manager PATCHes `paidCash`.

### 7.2 `POST /api/ai/split-rules` (P4-T10)

```json
// request (organizer only)
{ "outingId": "-Nx1", "text": "It's Omar's birthday, he doesn't pay" }
// 200, writes nothing
{ "exceptions": [ { "memberId": "uidOmar", "reason": "Birthday" } ],
  "note": "Omar's birthday: he pays nothing.",
  "ignored": [ "Sara covers Mariam (not supported)" ] }
```

Text ≤ 300 chars. The server sends Gemini only the going members' `[{id, name}]` (no prices, no
emails) with a schema where `memberId` is an **enum of the member ids**, so the model can't invent
people. Validation (`lib/splitRules.js`, pure, tested): known going member, not already settled,
reason 1-30 chars, no duplicates, at least one person still pays; anything else goes to `ignored`.
The app shows the preview in `ExceptionsSheet`; Apply calls the existing `setExceptions`. Timeout or
5xx → "Couldn't read that. Pick people below instead." (the manual list is always there). Exceptions
only; see open question Q1 ("covers").

### 7.3 `POST /api/ai/venue-suggestions` (P5-T7, cut item #1)

```json
// request (any signed-in member)
{ "prompt": "Something active and cheap for 5 near Zamalek", "groupSize": 5,
  "near": { "lat": 30.06, "lng": 31.22 } }
// 200, writes nothing
{ "suggestions": [ { "venueId": "smash-padel", "reason": "Active, 100 EGP deposit, in Zamalek" } ] }
```

The server reads `venues` and `menus` and sends a compact list (id, name, kind, area, average dish
price in EGP, deposit in EGP, distance if `near` is given, at most 30). Schema with `venueId` as an enum.
It drops unknown ids and duplicates and keeps at most 3. New outing gets "Suggest places"; failure →
"Pick places yourself".

### 7.4 `POST /api/notify` (P5-T2)

```json
// request
{ "event": "bookingAccepted", "outingId": "-Nx1", "to": ["uidSara"] }   // "to" only for invited, cashConfirmed
// 200
{ "ok": true, "recipients": 3, "pushed": 2 }
```

The server always computes recipients and checks the caller against the live outing; it never
trusts a recipient list beyond `to ⊆ members`. **Default event table, to be aligned with the
proposal's 9 events (user step, phase 5), plus 2 for the venue manager (#24):**

| # | event | caller must be | state check | recipients | route |
|---|---|---|---|---|---|
| 1 | invited | organizer | `to` ⊆ members | `to` | /outing |
| 2 | placeChosen | organizer | `venueId` set | going members − caller | /outing |
| 3 | bookingRequested | member, or internal | `pendingVenue` | venue manager | /manage/booking |
| 4 | bookingAccepted | venue manager (organizer if none) | `confirmed` | going members | /outing |
| 5 | bookingRejected | venue manager | `rejected` | going members (with reason) | /outing |
| 6 | billClosed | organizer | `billClosed` | members with `toPay > 0` − caller, venue manager | /bill |
| 7 | cashPending | member | own status `cashPending` or `instapayPending`, or own deposit pending by InstaPay (#29) | venue manager | /manage/booking |
| 8 | cashConfirmed | venue manager | `to`'s status `paidCash` | `to` | /bill |
| 9 | settled | manager, or internal | `settled` | organizer, venue manager (if not the caller) | /bill |
| 10 | memberDeclined | the member who declined | declined, venue has the request | venue manager | /manage/booking |
| 11 | cancelled | organizer | `cancelled` (sent only if the venue had the request) | going members, venue manager | /outing |

The venue manager's copy of any update always opens `/manage/booking` (billClosed has its own text).

For each recipient: write `notifications/{uid}/{event}_{outingId}[_{subject}]` = `{event, title, body,
route, outingId, at: ISO}` (deterministic id → a retry doesn't duplicate the inbox); read
`users/{uid}/fcmTokens`; `messaging.sendEachForMulticast({tokens, notification: {title, body},
data: {route, outingId, event}, android: {priority: "high"}})`; delete tokens that fail with
`messaging/registration-token-not-registered`, `messaging/invalid-registration-token` or
`messaging/invalid-argument`. A push that throws is logged and never undoes the inbox write. The app
calls notify fire-and-forget after its own write succeeded; a failure never blocks the user.

`POST /api/notify/test` (#21): signed-in caller, empty body. Pushes "Test notification" (route
`/notifications`) to the caller's own `fcmTokens` only, writes no inbox entry, and answers
`{ ok, tried, succeeded }`. It stays for debugging only: the app has no button for it (#32 replaced
it with "Mark all as read").

**Vercel env vars** (never in `.env` or the repo): `FIREBASE_SERVICE_ACCOUNT` (whole JSON on one line),
`DATABASE_URL`, `GEMINI_API_KEY`, optional `GEMINI_MODEL`.

---

## 8. Photos, caching, location

**Cloudinary, unsigned** (`lib/services/cloudinary_api.dart`):
- `Future<String> upload(String filePath, {required String folder})`: `http.MultipartRequest` POST to
  `https://api.cloudinary.com/v1_1/$cloud/image/upload` with fields `upload_preset`, `folder`
  (`rooga/profiles` or `rooga/dishes`) and file `file`; returns `secure_url`.
- `static String thumb(String url, int px)` inserts `c_fill,w_$px,h_$px,q_auto,f_auto/` after
  `/upload/`; used by `DishPhoto` and the avatar.
- Profile: `image_picker` (camera or gallery sheet, `imageQuality: 80`, `maxWidth: 1080`) →
  `UserProvider.setPhoto(path)` → upload → PATCH `users/{uid}/photoUrl`. `PersonAvatar` gets an optional
  `photoUrl`, used for the user's own avatar on Profile and Home (friends stay letters: `users` is
  owner-only).
- Dishes: on Save, `VenuesProvider` uploads a local `photoPath` first and swaps in the URL. If the
  upload fails (or Cloudinary isn't set up), the dish is saved **without** a photo (`MenuItem.toJson`
  drops non-https paths) and a SnackBar says "Saved without photo". In demo the local path stays, as
  today. The URLs are swapped into the copy that is sent; the screen gets them only after the PUT
  works, so a failed save (offline) keeps the local path and the next save retries the upload.
- Venue cover photo (manager, Venue tab "Your page", live with Cloudinary only):
  `VenuesProvider.setCoverPhoto(venueId, path)` uploads to `rooga/venues`, then PATCHes `photoUrl`.
- Images are never deleted (that needs a signed request); the report notes it.

**Hive** (`lib/services/local_cache.dart`): one box `cache`, values are **JSON strings** (no
TypeAdapters, no codegen). `LocalCache.open()` = `Hive.initFlutter()` + open box.
- `saveVenues(List<Venue>)` / `loadVenues()` with `{savedAt, venues: [ {id, ...toFullJson()} ]}`.
- `saveDraft(uid, outingId, own, shared)` / `loadDraft` / `clearDraft` (cart drafts).
- `VenuesProvider.load()`: show the cache at once → fetch → on success replace and save → on error keep
  the cache and set `loadError` ("Offline. Showing places saved 12:40"). Airplane mode still shows
  venues.
- Cart drafts: `MenuScreen` calls `outings.saveDraft(...)` on each quantity change and restores in
  `didChangeDependencies`; `confirmMyOrder` clears it. The screen never touches the cache. No separate
  CartProvider (the menu screen already owns its cart state; the plan's "cart" provider is folded into
  `OutingsProvider`, and "rewards" into `UserProvider`).

**Location** (`lib/services/location_service.dart`):
- `Future<({double lat, double lng})?> here()` per the geolocator docs: `isLocationServiceEnabled` →
  `checkPermission` → `requestPermission` → `getCurrentPosition(locationSettings: LocationSettings(
  accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 8)))`, falling back to
  `getLastKnownPosition`. Returns null when off or denied.
- `VenuesProvider`: `locate()`, `double? distanceKm(Venue)` (`Geolocator.distanceBetween / 1000`),
  `nearMeFirst` sort; `@visibleForTesting setHere(lat, lng)`.
- Explore: "Near me" `FilterChip` (asks for permission only when tapped); "1.2 km" in the row's
  secondary text; denied → SnackBar "Turn on location to sort by distance".
- Managers: "Use my location" on the Venue tab (`VenuesProvider.setLocationHere`) saves the phone's
  position as the venue's `lat`/`lng` (PATCH), so venues created in the app get a distance too.
- Android `ACCESS_COARSE_LOCATION`; iOS `NSLocationWhenInUseUsageDescription`.
- Seed coordinates (invented points in real areas):

| Venue | Area | lat, lng |
|---|---|---|
| Café Nile | Zamalek | 30.0609, 31.2234 |
| Zamalek Smash Padel | Zamalek | 30.0665, 31.2160 |
| Sakia Rooftop | Garden City | 30.0366, 31.2317 |
| Strike Alley Maadi | Maadi | 29.9602, 31.2569 |
| The Locked Room | Heliopolis | 30.0911, 31.3225 |
| Puzzle Box | New Cairo | 30.0074, 31.4913 |

---

## 9. Security rules (`database.rules.json`)

**Phase-0 note.** The console's test mode (`".read"/".write": "now < <date>"`) is open to anyone and is
allowed only until phase 1. In P1-T10 the user pastes `database.rules.json` (Console → Realtime
Database → Rules → Publish). From then on the committed file is the source of truth.

**Per phase.** The committed file is the final (phase 4+) version and is safe to publish from phase 1
(the outing rules are unused until phase 3). Phase 3 temporarily adds two clauses (P3-T9) and phase 4
removes them again (P4-T11):

```text
outings/$oid/depositsPaid/$uid  add  ".write": "auth != null && auth.uid === $uid
   && root.child('outings/' + $oid + '/members/' + auth.uid).exists()
   && root.child('outings/' + $oid + '/status').val() === 'deposits'"
outings/$oid/status/.write      add  || (MEM && data.val() === 'deposits'
   && (newData.val() === 'pendingVenue' || (newData.val() === 'confirmed' && NOMGR)))
```

(MEM / NOMGR as in the file: caller is a member; the outing's `venueId` is set and
`venueManagers/{venueId}` doesn't exist.) Removing both is what makes deposits backend-only.

**Kept in the final version (changed after the phase 3 review):** the organizer-only form of the
deposits status move, so "Confirm booking" (§2.2) still works in phase 4 when an invitee never
answers or the backend's advance failed:

```text
outings/$oid/status/.write   final  || (ORG && data.val() === 'deposits'
   && (newData.val() === 'pendingVenue' || (newData.val() === 'confirmed' && NOMGR)))
```

(ORG: `outings/{oid}/organizerId == auth.uid`.) The rules can't count deposits, so the app decides
when (the button only shows once everyone going has paid), as for every other status move (§2.1).
In phase 3 the MEM clause above already covers it; P4-T11 removes only the MEM clause, never this one.
From phase 4, `decline()` no longer runs the deposit advance itself (an ordinary member can't move
`deposits` any more); the organizer gets the "Confirm the booking" to-do instead. Its order-step
advance stays (order → … is any member's move).

How the file reads:
- Nothing is granted unless a rule grants it. The Admin SDK bypasses rules, which is how `payments`,
  `depositsPaid` (phase 4+), `paidOnline`, `loyalty`, `pointsHistory` and `notifications` are written.
- `users/{uid}` is owner-only (that keeps `fcmTokens` and `email` private). `role` can't change;
  a new account is always a `member`; `venueId` can't change (the admin sets it); `username` must
  match `usernames/{username}`. `friends` and `blocked` are written by the backend's friend endpoints.
- `venueManagers/{venueId}`: not writable from the app (the admin sets it). `venues/{id}` and `menus/{id}`: that venue's manager; menu prices must be whole
  EGP (`% 100 === 0`), because `bill_split.dart` rejects other prices; photo URLs must be `https://`.
- `outings`: readable by members and by the manager of the outing's `venueId`; the manager's list is
  the `orderBy="venueId"` query, allowed only for the caller's own venue (`query.equalTo != null`
  guards the null case). **Create** is restricted: organizer is the caller and a member; the initial
  status is `vote` (no venue) or `order`/`pendingVenue` (venue set); and the new outing may not contain `votes`, `declined`, `orders`, `sharedOrders`,
  `ordersConfirmed`, `depositsPaid`, `paymentStatuses`, `payments`, `closedBill`, `rejectReason`,
  `tableLabel`, `served` or `isLive: true` (a create grant cascades over the whole subtree, so child
  `.write` rules can't block these).
- After create, every child a client writes has its **own** `.write` (no `$other` catch-all, no strict
  `$other: false` schema): `name`, `date`, `members/$uid`, `venue`, `venueId`, `status`, `joined/$uid`,
  `declined/$uid`, `votes/$uid`, `orders/$uid`, `sharedOrders/$uid`, `ordersConfirmed/$uid`,
  `paymentStatuses/$uid`, `closedBill`, `exceptionReasons`, `exceptionsNote`, `rejectReason`,
  `tableLabel`, `isLive`, `served`. Unknown keys are simply not writable.
- `orders` lines must name a dish in the outing's frozen `venue/menu` (otherwise `Outing.items` would
  throw on everyone's phone).
- Every manager check is `venueId exists && venueManagers/{venueId} == auth.uid`, so `null == null`
  can never pass.
- `root`/`data` are the state **before** a multi-path update and `newData` the state **after**. Coupled
  writes use that: `closeVote` checks the new `venueId` through `newData.parent()`; `closedBill`
  requires `newData` status `billClosed`; status `billClosed` requires a new `closedBill`; the
  manager's Accept checks the old status `pendingVenue`. Creation-time lookups (`userOutings`,
  `venueManagers`, `venues`, `usernames`) climb `newData.parent()` to the new root (3 levels from
  `users/$uid/x` and `userOutings/$uid/$oid`, 2 from `venues/$id` and `venueManagers/$id`).
- `userOutings/{uid}/{oid}`: the owner, or the outing's organizer (checked on the new root, so create
  + fan-out work in one PATCH); the value must be `true` and `{uid}` must be a member.

Run the Rules Playground checks in P6-T3 (member, manager, stranger).

---

## 10. Push and reminders (phase 5)

- **Keys** (`lib/app.dart`): `final navigatorKey = GlobalKey<NavigatorState>();` and
  `final messengerKey = GlobalKey<ScaffoldMessengerState>();` (the messenger key arrives in P2-T2 with
  `ErrorSnackListener`), both passed to `MaterialApp`.
- **Deep links** (`lib/services/deep_links.dart`): pure `routeFor(Map data)` allows `/outing`,
  `/bill`, `/menu` and `/manage/booking` with a non-empty `outingId`, and `/friends` (friend
  requests) without one; anything else opens `/notifications`. `openFromPayload(data)` pushes it through
  `navigatorKey.currentState`. The route guards still apply. If the session is still restoring, the
  link waits in `auth.pendingLink` and opens after sign-in. `LiveOuting` handles an outing that isn't
  loaded yet.
- **`PushService`** (`lib/services/push_service.dart`, live only, after sign-in):
  `Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)` in `main()` inside
  try/catch (failure → no push, never a crash); `requestPermission()` (covers Android 13
  `POST_NOTIFICATIONS`); `getToken()` → PATCH `users/{uid}/fcmTokens/{token}: true`;
  `onTokenRefresh` writes the new token; sign-out deletes it.
  - Foreground `onMessage`: SnackBar through `messengerKey` with the title and an "Open" action; also
    reloads notifications. This is the "banner": no channel setup, testable.
  - Background tap: `onMessageOpenedApp.listen((m) => openFromPayload(m.data))`.
  - Closed: `getInitialMessage()` awaited after `auth.restore()` and the first frame
    (`addPostFrameCallback`).
  - Notification + data messages, so the system tray shows them without a background isolate.
- `lib/firebase_options.dart` and `android/app/google-services.json` **are committed**: they are public
  client config, and a fresh clone must compile.
- **Local reminders** (`lib/services/reminder_service.dart`, flutter_local_notifications, cut item #3):
  `init()` creates the Android channel `reminders`, `tz.initializeTimeZones()` and
  `tz.setLocalLocation(tz.getLocation('Africa/Cairo'))` (Egypt only, so no flutter_timezone).
  `syncAll(List<Outing> upcoming)` = `cancelAll()` then, for each joined, not cancelled/rejected outing
  with a future date, `zonedSchedule` at −1 day and −1 hour with
  `AndroidScheduleMode.inexactAllowWhileIdle` (no exact-alarm permission). Ids
  `(outingId.hashCode & 0x3fffffff) * 2 + k`. `OutingsProvider` calls it (debounced) after every load or
  stream change: one idempotent call covers join, decline, date change and cancel. Needs Android
  core-library desugaring in `android/app/build.gradle.kts` (`isCoreLibraryDesugaringEnabled = true` +
  the `desugar_jdk_libs` dependency) and the plugin's receivers in `AndroidManifest.xml`. Needs the
  `timezone` package as a direct dependency (open question Q3). Reminder taps open `/outing` through
  `openFromPayload`.
- **Notifications screen** (`/notifications`, the bell on Home): `NotificationsProvider` `load()`
  (GET `notifications/{uid}`, newest 50), `unreadCount` (entries with `at > user.inboxSeenAt`),
  `isUnread(n)`, `markAllRead()` (#32: the app bar's "Mark all as read"; one PATCH of
  `users/{uid}/inboxSeenAt`, only when something is unread). Opening the screen only reloads; unread
  updates show "New" until the user marks all as read.

---

## 11. Task breakdown

> This is the original build plan, kept as a record. Later changes (`docs/change-requests.md`)
> replaced some of it: friend codes became usernames with two-way requests, the Inbox tab became
> the Outings tab plus a Notifications screen, Welcome and venue claiming were removed (the admin
> makes manager accounts), and the app is dark only. Sections 1 to 10 describe the app as it is.

Legend: **Needs user** = an account, key, console action or approval first. **LIVE** = only the user
can fully verify it on a device or the console (the logic is still unit-tested). Every task ends with
`dart format .`, `flutter analyze` (no issues) and `flutter test` (all pass, the reference bill
included); backend tasks also run `npm test` in `backend/`. The logic tests (`bill_split_test`,
`points_test`) are never edited except to add cases. One branch per phase (`feature/phase1-accounts`,
...), per the user's habit.

### Phase 1: Accounts and profiles (Nov 15-18)

**P1-T1 Services container and DbApi upgrades**
- Files: new `lib/services/services.dart`, `lib/services/push_id.dart`; `lib/services/db_api.dart`
  (mutable `token`; `url(path, {query})` merging auth with JSON-quoted `orderBy`/`equalTo`;
  `update(Map paths)` = `PATCH {base}/.json`; `onUnauthorized` callback + one retry on 401);
  `lib/app.dart` (`AppProviders(services:)`), `lib/main.dart`.
- Done: demo behaves exactly as today; `Services.fromEnv` builds what `.env` allows.
- Tests: `test/services/db_api_test.dart` (query merge + quoting, multi-path PATCH URL and body,
  401 → refresh → retry once); `test/services/push_id_test.dart` (20 chars, time-ordered, unique);
  `test/services/services_test.dart` (no env → `isDemo`).

**P1-T2 Session model and AuthApi**
- Files: new `lib/models/session.dart`, `lib/models/models.dart`, new `lib/services/auth_api.dart`.
- Done: signUp, signIn and refresh wrapped; error codes parsed (including `WEAK_PASSWORD : ...`).
- Tests: `test/services/auth_api_test.dart` with MockClient (success bodies, `EMAIL_EXISTS`,
  `WEAK_PASSWORD`, `INVALID_LOGIN_CREDENTIALS`, form-encoded refresh body, snake_case refresh response,
  Session JSON round trip).

**P1-T3 AuthProvider: persistence and refresh**
- Files: new `lib/providers/auth_provider.dart`.
- Done: `restore`, `signUp`, `signIn`, `signOut`, single-flight `refreshIfNeeded`, timer,
  `services.setToken`, `AuthProvider.demo()`; network errors never sign out.
- Tests: `test/providers/auth_provider_test.dart` (mock prefs + FixedClock + MockClient): expired
  session refreshes on restore; rejected refresh signs out; offline refresh keeps the session; two
  concurrent `refreshIfNeeded` calls make one request; signOut clears prefs.

**P1-T4 Provider wiring with sessions**
- Files: `lib/app.dart` (`AuthProvider.demo()` default; proxies from §4.2), `lib/main.dart` (restore,
  initial route), `lib/providers/settings_provider.dart` (theme saved in prefs),
  `lib/providers/venues_provider.dart` (`useSession`: load after a session, deferred with a microtask).
- Done: every existing test passes unchanged; live mode loads venues only after sign-in; no
  "markNeedsBuild called during build" on sign-in or sign-out.
- Tests: `test/providers/settings_provider_test.dart`; a widget test that swaps the session in and out
  under `AppProviders` without errors.

**P1-T5 Users node, AppUser and UserProvider in live mode**
- Files: new `lib/services/users_api.dart` (createProfile with friend-code retry, fetch, fetchPoints
  from `loyalty/{uid}`, setPhotoUrl); `lib/models/app_user.dart` (drop `points`, add `email`,
  `friendCode`, `firstName`); `lib/providers/user_provider.dart` (delete `CurrentUser`; holds AppUser,
  `points`, `friends`, `useSession`); `lib/providers/payments_provider.dart` (`user.points`);
  `lib/screens/home/home_screen.dart`, `lib/screens/profile/profile_screen.dart`,
  `lib/screens/bill/payment_panel.dart` (mechanical: `.user.points` → `.points`).
- Done: sign-up writes `users/{uid}` and `friendCodes/{code}` in one PATCH; live shows the real name and
  the loyalty balance (0 until phase 4); demo still shows Youssef with 240.
- Tests: update `test/models/json_test.dart:84-90` (no points); `test/services/users_api_test.dart`
  (exact PATCH body; code collision retry).

**P1-T6 Sign-in and sign-up screen**
- Files: new `lib/screens/welcome/auth_form_screen.dart`; `lib/screens/welcome/welcome_screen.dart`
  (live: cards push `/auth/form` with the role); `lib/router.dart` (`Routes.authForm`).
- Done: validation, a SnackBar per error code, busy state, success routes by role; light and dark.
- Tests: `test/screens/auth_form_test.dart`: empty email and short password show field errors (the
  plan's phase-6 widget test); `EMAIL_EXISTS` from MockClient shows its SnackBar.

**P1-T7 Route guards and logout**
- Files: `lib/router.dart` (`onGenerateRoute(settings, {auth})`), `lib/app.dart`,
  `lib/screens/profile/profile_screen.dart`, `lib/screens/venue/venue_settings_screen.dart`.
- Done: guard table from §5; logout → `pushNamedAndRemoveUntil(Routes.auth, ...)`.
- Tests: `test/screens/guards_test.dart` (signed out `/` → Welcome; member `/manage` → MemberShell;
  manager without venue → setup; demo → no guards).

**P1-T8 Manager venue setup (claim or create)**
- Files: new `lib/screens/venue/venue_setup_screen.dart`; `lib/services/venues_api.dart`
  (`fetchClaims`, `claim`, `createVenue`); `lib/providers/auth_provider.dart` (session venueId);
  `lib/router.dart` (`/manage/setup`); `lib/screens/venue/bookings_screen.dart`,
  `venue_menu_screen.dart`, `venue_settings_screen.dart`, `venue_shell.dart`
  (`user.venueId ?? managedVenueId`).
- Done: a new manager claims Café Nile and lands on `/manage`; demo unchanged.
- Tests: MockClient claim PATCH body; setup screen lists only unclaimed venues.

**P1-T9 Cloudinary and profile photo**
- Files: new `lib/services/cloudinary_api.dart`; `lib/providers/user_provider.dart` (`setPhoto`);
  `lib/widgets/profile_photo_button.dart` (camera/gallery sheet, used by
  `lib/screens/profile/profile_screen.dart` and, for managers, the "Your account" card on
  `lib/screens/venue/venue_settings_screen.dart`); `lib/widgets/person_avatar.dart`
  (optional `photoUrl`, letter fallback).
- Needs user: Cloudinary account + unsigned preset + `.env` values. **LIVE** (real upload).
- Tests: MockClient multipart (preset and folder fields, `secure_url` returned, error mapped);
  `thumb()` URL test.

**P1-T10 Publish rules and the phase-1 check**
- Files: `README.md` (short "Rules" section: how to publish `database.rules.json`).
- Needs user: publish `database.rules.json` (ends test mode). **LIVE**: a member and a manager each
  sign up, add a photo, kill and reopen the app (still signed in), log out.

### Phase 2: Venues, menus and caching (Nov 19-22)

**P2-T1 Venue location fields and split seed**
- Files: `lib/models/venue.dart` (lat, lng, photoUrl in constructor, JSON and `copyWith`;
  `priceLevel`); `lib/models/menu_item.dart` (`toJson` writes only `https://` photo URLs);
  `lib/services/fake_data.dart` (coordinates from §8); `tool/make_seed.dart` (also writes
  `seed/venues.json` and `seed/menus.json`); `seed/*.json`.
- Done: the seed has coordinates; `setDeposit` keeps lat/lng.
- Tests: `test/models/json_test.dart` (lat/lng round trip; `copyWith` keeps them; a local photo path is
  not written).
- Needs user: import `seed/venues.json` at the `venues` node and `seed/menus.json` at `menus`
  (an app-created venue is deleted by it; see §12 Phase 2 step 1).

**P2-T2 Manager edits written to the database**
- Files: `lib/services/venues_api.dart` (`saveVenue` = PATCH `venues/{id}`, `saveMenu` = PUT
  `menus/{id}` with positions); `lib/providers/venues_provider.dart` (background write after the local
  change, refetch + `lastError` on failure, dish ids from `push_id`); `lib/widgets/dish_photo.dart`
  (`Image.network` for https, `Image.file` otherwise, placeholder on error); new
  `lib/widgets/error_snack_listener.dart`; `lib/app.dart` (`messengerKey`, `MaterialApp.builder`).
- Done: a dish edited on one phone shows on the other after refresh; `removeMenuItem` still returns the
  index for Undo.
- Tests: MockClient sees PUT `menus/cafe-nile` with the new dish; a 500 restores the server copy and
  sets `lastError`; DishPhoto branch test.

**P2-T3 Dish photos to Cloudinary**
- Files: `lib/screens/venue/dish_editor_sheet.dart`, `lib/providers/venues_provider.dart`.
- Done: upload on save, URL stored; failure saves without the photo and says so.
- Tests: provider test with MockClient upload success and failure. **LIVE.**

**P2-T4 Hive cache, cached first**
- Files: new `lib/services/local_cache.dart`; `lib/main.dart` (open it in live mode);
  `lib/providers/venues_provider.dart` (cache → fetch → save; `refreshIfStale`).
- Done: venues show in airplane mode.
- The cached copy is read-only: `canEdit` is false until a fetch succeeds, and the manager's Menu and
  Venue pages show `VenueReadOnlyNote` ("Offline. This is the copy saved on your phone…", with
  Retry) with their controls off, because a whole-menu PUT of an old copy would delete newer dishes.
  Each successful save also updates the cache. `load()` called while a load runs returns that load
  (one fetch at a time), and a load that lands while a venue has queued or new edits keeps the copy
  on screen for that venue.
- Tests: `test/services/local_cache_test.dart` (`Hive.init(tempDir)` round trip); provider shows the
  cached list and `loadError` when MockClient throws. **LIVE** airplane-mode check.

**P2-T5 Explore: pull to refresh, states and price filter**
- Files: `lib/screens/explore/explore_screen.dart` (RefreshIndicator; loading, empty "No places
  match", error with Retry; price FilterChips "Budget", "Mid", "Treat" from `priceLevel`).
- Tests: widget tests for the price filter, the empty state and the error state.

**P2-T6 GPS distance and "Near me"**
- Files: new `lib/services/location_service.dart`; `lib/providers/venues_provider.dart`;
  `lib/screens/explore/explore_screen.dart`; `android/app/src/main/AndroidManifest.xml`;
  `ios/Runner/Info.plist`.
- Tests: `setHere` sorts by distance and rows show "x.x km"; denied keeps A-Z. **LIVE** permission prompt.

**P2-T7 Venue details screen**
- Files: new `lib/screens/explore/venue_screen.dart` (id from `ModalRoute`; info, distance, rules, menu
  by section with photos, "Plan an outing here" → `/new-outing` with the id); `lib/router.dart`
  (`Routes.venue`); explore rows open it.
- Tests: opens Café Nile from Explore and shows its sections; unknown id shows a not-found state.

**P2-T8 Phase-2 check**
- Files: none (rules already cover venues and menus).
- Needs user. **LIVE**: the manager edits a dish, a member pulls to refresh and sees it; airplane mode
  still lists venues; a member's write to `venues` is denied in the Rules Playground.

### Phase 3: Outings, booking and live data (Nov 23-28)

**P3-T1 SSE parser and event stream (build first)**
- Files: `lib/services/db_api.dart` (`events(path, {query})`); new `lib/services/db_stream.dart`
  (`DbEvent`, SSE line parser, pure `applyEvent`).
- Tests: `test/services/db_stream_test.dart` with `MockClient.streaming`: lines split across chunks;
  put `/`, put deep, patch with slash keys, null deletes; keep-alive ignored; `auth_revoked` →
  `AuthRevoked`; `cancel` → `DbReadDenied`.

**P3-T2 watchPath: reconnect, token refresh, polling fallback**
- Files: new `lib/services/live_value.dart`.
- Done: §6.2 behaviour.
- Tests: `test/services/live_value_test.dart` (zero backoff): auth_revoked → `refreshToken(force: true)`
  and reconnect; 3 failures → GET polling; `cancel` stops; cancelling the subscription closes the request.

**P3-T3 Outing status model**
- Files: `lib/models/outing.dart` (`OutingStatus`, `status`, `stage` getter, `venueId`, `rejectReason`,
  `createdAt`, `served`, `joinedIds`/`declinedIds`, `goingIds`, `member` fallback, `copyWith`, legacy
  `stage` fallback); `lib/services/fake_data.dart` (`stage:` → `status:`; fridayDinner stays
  `deposits`); `lib/providers/outings_provider.dart` (mechanical; demo `confirmBooking` →
  `confirmed`); `lib/providers/todos.dart` (skip cancelled; use `goingIds`);
  `lib/widgets/status_chip.dart` (waiting, notAccepted, settled, cancelled);
  `lib/screens/home/home_screen.dart`, `lib/screens/venue/bookings_screen.dart` (chip by status).
- Done: the demo UI looks identical; all existing tests pass unchanged.
- Tests: `json_test` round trip with the new fields; legacy `stage` JSON parses; status→stage table;
  `goingIds` excludes declined and pending invitees in live JSON.

**P3-T4 OutingsApi and pure write builders**
- Files: new `lib/services/outing_writes.dart` (create fan-out, invite, join, decline, vote, closeVote,
  confirmOrder, payDepositDirect, advance, accept, reject, askAgain, cancel, setDate, setExceptions);
  new `lib/services/outings_api.dart` (`update`, `fetch`, `watchIndex`, `watchOuting`,
  `watchBookings(venueId)`, `hasManager(venueId)`).
- Tests: `test/services/outing_writes_test.dart` (exact path maps for each action);
  `test/services/outings_api_test.dart` (MockClient: create is one root PATCH containing the outing and
  every `userOutings` entry; bookings URL uses `orderBy="venueId"&equalTo="cafe-nile"`).

**P3-T5 OutingsProvider in live mode**
- Files: `lib/providers/outings_provider.dart` (`useSession(session, me:)` deferred with a microtask;
  `me` from the session; subscriptions map; background writes with refetch + `lastError`;
  write-reread-advance with `afterPlanning`; fake replies only in demo; `_bookings` for managers;
  `tryById`, `watch(id)`, `bookingsStream`, `fetch(id)`, `pauseLive`/`resumeLive`); `lib/app.dart`
  (`ChangeNotifierProxyProvider2<AuthProvider, UserProvider, OutingsProvider>`).
- Done: two providers on scripted streams see each other's votes; manager bookings never appear in
  invites or todos.
- Tests: `test/providers/outings_live_test.dart` with a test-only `OutingsApi` subclass: a stream event
  updates `byId`; a failed vote refetches and sets `lastError`; the last order confirmation writes the
  next status; `outings_test.dart` passes unchanged.

**P3-T6 StreamProvider wrappers and lifecycle**
- Files: new `lib/widgets/live_outing.dart`, `lib/widgets/lifecycle_watcher.dart`;
  `lib/screens/outing/outing_screen.dart`, `lib/screens/bill/bill_screen.dart`,
  `lib/screens/menu/menu_screen.dart`, `lib/screens/venue/booking_detail_screen.dart` (wrapped in
  `LiveOuting`); `lib/screens/venue/venue_shell.dart` (`StreamProvider<List<Outing>>`); `lib/app.dart`.
- Done: unknown id → spinner then "no longer available", never a `StateError`; paused closes streams,
  resumed refreshes the token and reopens them.
- Tests: `test/widgets/live_outing_test.dart` (update arrives through the stream; missing id);
  lifecycle test sending `paused` then `resumed`.

**P3-T7 Booking handshake and cancel**
- Files: `lib/providers/outings_provider.dart` (`acceptBooking`, `rejectBooking`, `askAgain`, `cancel`,
  live `payMyDeposit` direct write + advance); `lib/screens/outing/stage_cards.dart` (waiting, not
  accepted with reason + "Ask again", cancelled); `lib/screens/outing/outing_screen.dart` (bottom bar:
  "Confirm booking" for the organizer once everyone going has paid, in demo and live, see §2.2);
  `lib/screens/venue/booking_detail_screen.dart` (Accept with optional
  table label; Reject sheet with a required reason); `lib/screens/outing/edit_outing_sheet.dart`
  ("Cancel outing" with a confirm sheet); `lib/providers/todos.dart` (organizer todo "Café Nile can't
  take you: ask again"); new `test/fixtures/outings.dart`.
- Done: with the test-local `pendingVenue` fixture, Accept → Booked and Reject → reason shown to
  members; cancel hides the outing from Home and the Inbox. `FakeData.outings` unchanged.
- Tests: `test/screens/booking_flow_test.dart`; provider tests for accept, reject, askAgain (clears
  `rejectReason`), cancel.

**P3-T8 Friend codes and invites**
- Files: `lib/services/users_api.dart` (`lookupCode`, `addFriend`); `lib/providers/user_provider.dart`
  (`friends`, `addFriend`); `lib/screens/profile/profile_screen.dart` (code card + Add a friend
  dialog); `lib/screens/new_outing/new_outing_screen.dart`, `lib/screens/outing/edit_outing_sheet.dart`
  (`UserProvider.friends`; "Add a friend" link when empty).
- Tests: MockClient lookup (found, not found, own code); dialog error texts; demo still lists the
  FakeData friends.

**P3-T9 Phase-3 rules and the two-device check**
- Files: `database.rules.json` (add the two phase-3 clauses from §9).
- Needs user: publish the rules. **LIVE**: on the phone and the emulator, a deposit paid on one shows on
  the other without refreshing; the manager's Accept appears instantly for the organizer; a stranger
  can't read the outing (Rules Playground); the manager's bookings query works (if it is rejected,
  switch to the `venueManagerId` fallback in §1).

### Phase 4: Bill split, payments and points (Nov 29-Dec 4)

**P4-T1 Close the bill**
- Files: new `lib/models/closed_bill.dart` (`fromSplit`, JSON); `lib/models/outing.dart` (`closedBill`);
  `lib/providers/outings_provider.dart` (`Future<void> closeBill(id)`: organizer, confirmed, one PATCH
  of `closedBill` + `status`); `lib/providers/payments_provider.dart` (`myShare` from the snapshot;
  `canPay` already exists since phase 3, §2.3); `lib/screens/bill/bill_screen.dart` ("Close the bill"
  card for the organizer); `lib/screens/bill/payment_panel.dart` (the live "Waiting for Sara to close
  the bill" text already exists since phase 3).
- Done: FakeData unchanged; payments in demo work as today.
- Tests: `test/models/closed_bill_test.dart`: the reference outing's snapshot has shares 780 / 645 / 0
  / 908 EGP and `leftToPay` 2,333 EGP, and survives JSON; closeBill on a confirmed outing writes both
  keys.

**P4-T2 Split test gaps**
- Files: `test/logic/bill_split_test.dart` (add only).
- Done: the plan's cases are covered: a shared dish, service and VAT, deposits, an exempt member,
  rounding (and "one person covering another" only if Q1 says yes).
- Tests: the new cases.

**P4-T3 Ordering at the table and cart drafts**
- Files: `lib/services/local_cache.dart` (drafts); `lib/providers/outings_provider.dart`
  (`saveDraft`, `loadDraft`, `confirmMyOrder` clears it); `lib/screens/menu/menu_screen.dart` (restore
  and save the draft; open while `confirmed` as "Add to the bill"); `lib/screens/outing/outing_screen.dart`
  ("Add to the bill" button while confirmed).
- Tests: a draft survives leaving and reopening the menu; ordering while confirmed adds bill items.

**P4-T4 Live orders board and "Mark as served"**
- Files: `lib/models/outing.dart` (`served` line keys, `remainingToServe`);
  `lib/services/outing_writes.dart` (`markServed`); `lib/providers/outings_provider.dart`;
  `lib/screens/venue/booking_detail_screen.dart` (kitchen card under `LiveOuting`: one row per line with
  a Switch and the text "Served").
- Tests: remaining-to-serve calculation; toggle writes `served/{lineKey}`. **LIVE** on two devices.

**P4-T5 Backend foundation**
- Files: `backend/package.json` (`firebase-admin`, `@google/genai`, `"test": "node --test"`); new
  `backend/lib/firebaseAdmin.js`, `backend/lib/http.js`, `backend/lib/points.js`,
  `backend/lib/outingFlow.js`, `backend/test/points.test.js`, `backend/test/outingFlow.test.js`;
  `backend/api/health.js` (reports `firebase: bool`, `gemini: bool`, never values).
- Needs user: service account key and Vercel env vars, redeploy.
- Tests: 760 EGP → 76 points; 200 points → 20 EGP off; `allDepositsPaid`/`allSettled` with declined
  and zero-share members; `allDepositsPaid` is false while an invitee who hasn't answered hasn't paid.

**P4-T6 /api/payments/online**
- Files: new `backend/api/payments/online.js`, `backend/lib/payments.js` (pure `checkPayment`,
  `buildUpdate`), `backend/test/payments.test.js`.
- Done: §7.1: checks, one atomic update with `ServerValue.increment`, and the status transaction.
- Tests: wrong status, amount mismatch, points not a multiple of 100, too many points, deposit with
  points, already paid, a negative (exempt) share, the exact multi-path update, ISO `at`.
  **LIVE** with curl and a real ID token after deploy.

**P4-T7 BackendApi and online payments in the app**
- Files: new `lib/services/backend_api.dart` (`payOnline`, `BackendException`);
  `lib/providers/payments_provider.dart` (`Future<PaymentQuote> pay`, in-flight lock,
  timeout → "try again"); `lib/providers/outings_provider.dart` (`Future<void> payMyDeposit` via backend in
  live); `lib/providers/user_provider.dart` (`setPoints(balance)`); `lib/screens/bill/payment_panel.dart`
  (await, busy, error SnackBar, "Demo payment: no real money moves"); `lib/screens/outing/stage_cards.dart`
  (deposit sheet awaits).
- Done: demo behaves as before; live online share and deposit go through the backend.
- Tests: `test/providers/payments_live_test.dart` (MockClient: success sets points from `balance`; 422
  re-quotes; timeout then verify shows paid; a double tap sends one request); existing bill tests pass.

**P4-T8 Cash and settled**
- Files: `lib/services/outing_writes.dart` (`chooseCash`, `confirmCash`, `settle`);
  `lib/providers/outings_provider.dart` (live: write, re-read, settle when the last share is paid);
  `lib/screens/venue/booking_detail_screen.dart`.
- Tests: confirming the last cash payment sets `settled` (demo and live with the test API).

**P4-T9 Rewards screen**
- Files: new `lib/screens/rewards/rewards_screen.dart` (balance in 44 Mono; history list with +76 /
  −200 in Plex Mono, each with a text label; empty and error states); `lib/router.dart` (`/rewards`);
  `lib/services/users_api.dart` (`fetchHistory`); `lib/providers/user_provider.dart` (`history`);
  `lib/screens/home/points_card.dart` (tap opens Rewards); `lib/services/fake_data.dart` (3 history
  entries, not outings).
- Cut: the history list is cut item #2 (keep the balance). Double-points promotions are out of scope.
- Tests: `test/screens/rewards_test.dart` (demo history; empty state).

**P4-T10 AI split rules**
- Files: new `backend/lib/gemini.js`, `backend/lib/splitRules.js`, `backend/api/ai/split-rules.js`,
  `backend/test/splitRules.test.js`; `lib/services/backend_api.dart` (`splitRules`);
  `lib/screens/bill/exceptions_sheet.dart` ("Describe it" field → preview chips → Apply; manual list
  stays).
- Needs user: `GEMINI_API_KEY` in Vercel. **LIVE** (real Gemini).
- Tests: validation drops unknown members and the "everyone exempt" case; widget test with a MockClient
  preview → Apply calls `setExceptions`; a 504 shows the fallback text.

**P4-T11 Phase-4 rules and the full check**
- Files: `database.rules.json` (remove the two phase-3 clauses; back to the committed final version,
  which **keeps** the organizer-only deposits clause, §9); `lib/providers/outings_provider.dart`
  (`decline()` drops its deposit advance; `confirmBooking()` stays as it is); `test/rules_file_test.dart`.
- Needs user: publish. **LIVE** (the plan's "done when"): a 4-person bill with a shared dish and a
  birthday splits correctly; one person pays online and earns points; another pays cash and the manager
  confirms; the outing becomes settled; a member's direct write to `depositsPaid` or `loyalty` is denied.

**P4-T12 Edit profile (course requirement B: "editable user profiles")**
- Profile tab gets an "Edit profile" action (member and manager): a simple form to change the display
  name (required, 2-40 characters, trimmed) next to the existing photo button. Saves `users/{uid}/name`
  through UsersApi/UserProvider; demo mode changes it in memory only. Check `database.rules.json`
  lets the owner write their own `name` (fix the rule if not). Keep it to one small screen or sheet.
- Tests: validation messages; save calls the API with the new name; demo mode updates the greeting.

### Phase 5: Push, reminders and venue suggestions (Dec 5-9)

**P5-T1 Navigator key and deep links**
- Files: `lib/app.dart` (`navigatorKey`); new `lib/services/deep_links.dart` (`routeFor`,
  `openFromPayload`); `lib/providers/auth_provider.dart` (`pendingLink`).
- Tests: `test/services/deep_links_test.dart` (allowed route pushes with the id; unknown → `/notifications`; `/friends` with no id;
  missing id; the guard stops a member reaching `/manage`).

**P5-T2 Backend notify**
- Files: new `backend/lib/notify.js` (pure `canTrigger`, `recipients`, `message`; send; token cleanup),
  `backend/api/notify.js`, `backend/test/notify.test.js`; `backend/api/payments/online.js` (internal
  `bookingRequested` and `settled`).
- Needs user: the proposal's 9 event names (before starting).
- Tests: permission and recipient table for all 11 events; deterministic inbox ids.

**P5-T3 Inbox updates and badge**
- Files: new `lib/models/app_notification.dart`, `lib/providers/notifications_provider.dart`;
  `lib/screens/inbox/inbox_screen.dart` (Updates section, `markSeen` on open);
  `lib/screens/shell/app_shell.dart` (Badge = todos + unread); `lib/app.dart`.
- Tests: unread count against `inboxSeenAt`; demo badge count unchanged.

**P5-T4 App calls notify after each event**
- Files: `lib/services/backend_api.dart` (`notify`); `lib/providers/outings_provider.dart` (after a
  successful write: invited, placeChosen, bookingRequested (when this client advanced), accepted,
  rejected, billClosed, cashPending, cashConfirmed).
- Tests: MockClient records POST `/api/notify` with the right event for three actions; none after a
  failed write; demo makes no calls.

**P5-T5 FCM**
- Files: `pubspec.yaml` (`firebase_core`, `firebase_messaging`); generated `lib/firebase_options.dart`
  and `android/app/google-services.json`; Gradle plugin lines from flutterfire; new
  `lib/services/push_service.dart`; `lib/main.dart`; `lib/services/users_api.dart` (`saveFcmToken`,
  `removeFcmToken`); `lib/providers/auth_provider.dart` (delete the token on sign-out).
- Needs user: `flutterfire configure`. **LIVE only** (not created in tests).
- The user has not run `flutterfire configure` yet, so the app must build and run without it: add a
  placeholder `lib/firebase_options.dart` whose `DefaultFirebaseOptions.currentPlatform` throws
  `UnsupportedError` (flutterfire overwrites this file with the real one). `main` wraps
  `Firebase.initializeApp` in try/catch; on failure push is simply off and everything else works. Do not
  add the google-services Gradle plugin or `google-services.json` by hand (flutterfire adds them).

**P5-T6 Local reminders (cut item #3)** (not built: cut, see decision 14 below)
- Files: `pubspec.yaml` (`flutter_local_notifications`, `timezone`); `android/app/build.gradle.kts`
  (core-library desugaring + `desugar_jdk_libs`); `android/app/src/main/AndroidManifest.xml`
  (receivers per the plugin README); new `lib/services/reminder_service.dart`;
  `lib/providers/outings_provider.dart` (debounced `syncAll`); `lib/main.dart`.
- Needs user: approve `timezone` (Q3). **LIVE**: an outing 61 minutes ahead fires the 1-hour reminder.
- Tests: pure `reminderTimes(outing, now)` (−1 day, −1 hour, past times skipped, cancelled skipped).

**P5-T7 AI venue suggestions (cut item #1)**
- Files: new `backend/lib/venueSuggestions.js`, `backend/api/ai/venue-suggestions.js`,
  `backend/test/venueSuggestions.test.js`; `lib/services/backend_api.dart`; new
  `lib/screens/new_outing/suggest_places_sheet.dart`; `lib/screens/new_outing/new_outing_screen.dart`.
- Needs user: the Gemini key from P4. **LIVE.**
- Tests: unknown ids dropped, capped at 3; widget success and "Pick places yourself" on failure.

**P5-T8 Phase-5 check**
- Files: none.
- Needs user. **LIVE** (the plan's "done when"): with the app closed, the organizer's phone gets
  "Booking accepted", and tapping it opens that outing; the Inbox badge counts it.

### Phase 6: Polish, tests and delivery (Dec 10-14)

**P6-T0 Simplify pass**
- Files: anything in `lib/` and `test/` built in phases 1-5 (not `backend/`, not the docs).
- Goal: the student must be able to read and explain every file. Remove what the plan doesn't need:
  dead or unused code, unused parameters and options, one-use abstractions/wrappers, duplicated
  helpers, extra machinery (retry layers, queues, caches beyond the Hive venue cache and cart drafts).
  Merge tiny files only when it clearly helps reading. Short comments where a reader would get stuck.
- Rules: behaviour stays the same (demo and live); every requirement row in `docs/requirements.md`
  stays met; keep the tests for the split, points, rules-relevant permissions and the main flows;
  delete only tests of removed code. Clear wins only; list what was removed and why.

**P6-T1 States sweep**
- Files: screens that load data (Home, Explore, Inbox, Outing, Bill, Bookings, Rewards, venue details).
- Done: loading, empty and error-with-Retry states; form validation; dark mode checked against
  `design/`; touch targets ≥ 48 dp; tooltips on icon buttons.
- Tests: one empty/error widget test per tab.

**P6-T2 Tablet layout**
- Files: `lib/screens/shell/app_shell.dart`, `lib/screens/venue/venue_shell.dart` (`NavigationRail`
  from 600 dp with `LayoutBuilder`).
- Tests: a 900 × 700 test finds the NavigationRail; landscape phone has no overflow. **LIVE** rotation.

**P6-T3 Rules Playground matrix**
- Files: `README.md` (the matrix and results).
- Needs user. **LIVE**: member, manager and stranger × read/write cases.

**P6-T4 README and setup docs**
- Files: `README.md`, `.env.example`, `backend/README.md`.
- Done: setup, demo mode, Firebase, rules, seed import at nodes, Vercel env vars, Cloudinary preset,
  flutterfire, test account emails (passwords out of band).

**P6-T5 Report and demo script drafts**
- Files: `docs/report.md` (architecture, data model §1, status table §2, API contracts §7, AI design and
  fallbacks, decisions and deviations below), `docs/demo-script.md` (two accounts, create → settled;
  warm `/api/health`; `useLiveStream = false` fallback).
- Needs user: final edit.

**P6-T6 Final verification and rehearsal**
- Done: format, analyze, test, `npm test`; deploy; a fresh clone builds by following the README;
  the demo runs end to end twice. Needs user. **LIVE** (rehearsals and the backup video).

### Decisions and deviations to put in the report

1. `planning` is stored as its three steps (vote, order, deposits).
2. The manager's bookings query is `orderBy="venueId"` (plan: `venueManagerId`); manager checks use
   `venueManagers/{venueId}`.
3. Every venue has a manager, made by the admin; managers can't sign up in the app.
4. Friends are two-way, by username request + accept; no email search, no contacts.
5. Working hours: a missing day is closed, no hours at all means always open.
6. The backend trusts the organizer's write-once bill snapshot (sanity-checked).
7. Online payment is one atomic multi-path update after the checks, with `ServerValue.increment`
   for points (simpler than the transaction first planned in §7.1).
8. Logout uses `pushNamedAndRemoveUntil` (plan: `pushReplacementNamed`).
9. No CartProvider / RewardsProvider: drafts go through `OutingsProvider`, rewards through `UserProvider`.
10. Card payments go through Paymob in test mode (#19; earlier simulated); deposits paid by card earn points.
11. Sessions are stored in plain SharedPreferences.
12. `firebase_options.dart` and `google-services.json` are committed (public client config).
13. Out of scope: double-points promotions (cut list #2).
14. Local reminders (P5-T6) are cut (cut list #3): FCM pushes cover the notifications, and they would
    need the `timezone` package (Q3).
15. Venue suggestions use the organizer's description of the group (typed in the sheet) plus the
    group size; invitees' preferences are not stored separately.
16. Venue managers have a Notifications screen too (#24): a bell with an unread badge in the app bar of
    each manager tab opens it. They get new booking requests, a member saying no, cancellations, cash
    and InstaPay to confirm, the closed bill and the settled bill (inbox and push); their copy opens the booking.
17. (Removed: every venue has a manager now, so every booking gets "Booking accepted" or
    "Booking not accepted".)
18. Known limitation: signing out offline can't delete the phone's push token, so the old user's
    pushes may still reach that phone until its token changes.

---

## 12. Manual steps for the user, per phase

**Phase 0 (finish):**
1. Push the repo to GitHub (`.env` is ignored).
2. Vercel: import the repo, Root Directory `backend`, framework "Other", deploy. Put the URL in `.env`
   as `BACKEND_URL` and open `/api/health`.
3. Check the database's test-mode date hasn't passed.

**Phase 1:**
1. Firebase Console → Realtime Database → Rules: paste `database.rules.json`, Publish (ends test mode).
2. Cloudinary (free): Settings → Upload → Add upload preset: **Unsigned**, name `rooga_unsigned`,
   folder `rooga`, formats jpg/png/webp/heic, max 5 MB, incoming transformation `c_limit,w_1080`. Put
   `CLOUDINARY_CLOUD_NAME` and `CLOUDINARY_UPLOAD_PRESET=rooga_unsigned` in `.env`.
3. Create test accounts: members `youssef@5rooga.test` and `sara@5rooga.test` in the app; the
   manager `cafenile@5rooga.test` is made by the admin and linked to Café Nile (`tool/test_accounts.dart`).

**Phase 2:**
1. Run `dart run tool/make_seed.dart`. In the console select the **`venues`** node → ⋮ → Import JSON →
   `seed/venues.json`; then the **`menus`** node → `seed/menus.json`. Never import at the root after
   phase 1: it wipes users. The `venues` import also deletes any venue added in the app (P1 "Add
   venue"), leaving its manager linked to a missing venue: first delete that venue's
   `venueManagers/<id>` and `users/<uid>/venueId` (the admin links the manager to a seeded venue instead), or copy
   `venues/<id>` and add it back after the import.
2. Allow location on the phone; on the emulator set a location (Extended controls → Location, e.g.
   Zamalek).

**Phase 3:**
1. Publish the phase-3 rules (P3-T9). The `.indexOn` for `venueId` comes with them.
2. Send a friend request between the member accounts and accept it.
3. Phone + emulator for the live check (run with `GRADLE_USER_HOME=C:\g`).

**Phase 4:**
1. Firebase → Project settings → Service accounts → Generate new private key. In Vercel → Settings →
   Environment Variables add `FIREBASE_SERVICE_ACCOUNT` (the whole JSON on one line) and `DATABASE_URL`.
   Keep the key file out of the repo.
2. Google AI Studio → API key → Vercel `GEMINI_API_KEY` (optional `GEMINI_MODEL`).
3. Redeploy; `/api/health` should show `firebase: true, gemini: true`.
4. Optional: set `loyalty/{uid}/points = 240` for Youssef in the console so the demo matches the
   reference example.
5. Publish the phase-4 rules (P4-T11). Answer Q1 before P4-T2.

**Phase 5:**
1. Give the proposal's 9 notification events (Q2) before P5-T2.
2. `npm i -g firebase-tools`, `firebase login`, `dart pub global activate flutterfire_cli`, then
   `flutterfire configure` (project, Android; iOS optional). Commit the generated files.
3. Check Cloud Messaging API (V1) is enabled in the console.
4. Approve the `timezone` package (Q3) or cut reminders.
5. On the Android 13+ phone allow notifications and turn off battery optimisation for 5rooga.
6. Push is demoed on Android only (iOS needs a paid Apple account).

**Phase 6:**
1. Rules Playground checks as member, manager and stranger.
2. Give test-account passwords to the examiners outside the repo.
3. Open `/api/health` a minute before presenting.
4. Rehearse twice and record a backup video; submit repo, README and report on Dec 15.

---

## 13. Open questions

- **Q1.** The plan's phase-4 tests include "one person covering another", but CLAUDE.md's split rules
  and `Bill` only support exceptions (pays 0, the others share it). CLAUDE.md says to ask before
  changing the rules. Default until you answer: no "covers"; the AI returns exceptions only.
- **Q2.** The plan says to notify after "each of the 9 workflow events in the proposal", but the
  proposal isn't in the repo. §7.4 has a default list of 9; please give the proposal's names so P5-T2
  matches it.
- **Q3.** Scheduling local reminders needs the `timezone` package as a direct dependency (it comes with
  flutter_local_notifications, but `zonedSchedule` needs a `TZDateTime`). Approve it, or reminders are
  cut (they are third on the cut list).
