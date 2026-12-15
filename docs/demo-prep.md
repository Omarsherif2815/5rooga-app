# 5rooga: architecture explained + demo prep

Notes for the pitch and the live demo. Slide numbers refer to `5rooga-pitch.pptx`.

---

## Part 1. The architecture (slide 9, "How it's built")

```
 Flutter app (phone)                                  Cloud
 ┌───────────────────────────┐
 │ Screens (Material 3)      │   sign in (REST)     ┌───────────────────────┐
 │   ↓ read / call           │ ───────────────────► │ Firebase Auth         │
 │ Providers (ChangeNotifier)│   read / write (REST)│ Firebase Realtime DB  │
 │   ↓                       │ ◄──── live (SSE) ─── │   + security rules    │
 │ Services (REST clients)   │                      └───────────▲───────────┘
 │   ↓                       │                                  │ admin writes
 │ Hive / SharedPreferences  │  HTTPS + ID token    ┌───────────┴───────────┐
 │ (cache on the phone)      │ ───────────────────► │ Our backend (Vercel)  │──► Gemini (AI)
 └──────────▲────────────────┘                      │ AI, payments, points, │──► Paymob (cards)
            │ push                                  │ friends, notifications│──► FCM (push)
            └────────────── Firebase Cloud Messaging ◄──────────────────────┘
 Photos: app → Cloudinary (direct upload), the URL is saved in the database.
```

### The four layers inside the app (and why)

| Layer | Folder | What it does | Why this way |
|---|---|---|---|
| Screens | `lib/screens/`, `lib/widgets/` | Material 3 widgets only, no logic | Small, readable screens; shared widgets (TicketCard, SplitBar, StatusChip) keep the look consistent |
| Providers | `lib/providers/` | App state as `ChangeNotifier`s: user, outings, venues, payments, notifications. `MultiProvider` at the root, `ChangeNotifierProxyProvider` where one provider needs another (outings need the signed-in user), `StreamProvider` for the live outing and the manager's bookings | The course's state-management approach. Screens just `watch`; providers update every screen at once |
| Services | `lib/services/` | One class per outside system: `AuthApi`, `DbApi`, `OutingsApi`, `BackendApi`, `CloudinaryApi`, `PushService`, `LocalCache` | All the HTTP in one place: URLs, the `?auth=<token>` param, errors to exceptions. Swapping the real services for `FakeData` gives the offline demo mode and makes tests easy |
| Logic | `lib/logic/` | Pure Dart: money in int piastres, the bill split, largest-remainder rounding, points | No Flutter imports, so it's unit tested (883 tests overall). Money is never a `double`, so no piastre is lost |

### Each outside service: what and why

| Service | Used for | Why this one |
|---|---|---|
| **Firebase Auth (REST)** | Email + password sign-up, sign-in, forgot password. The ID token is kept in SharedPreferences, so you stay signed in | Lecture 7 approach: plain `http` calls, no heavy SDK |
| **Firebase Realtime Database (REST)** | All app data: users, venues, menus, outings, orders, bills, notifications | Lecture 7. JSON tree fits our data; **security rules** (`database.rules.json`) decide who can read and write each part (only members and that venue's manager see an outing; a phone can never mark itself paid) |
| **Live updates (SSE)** | The outing screen and the manager's bookings update by themselves on every phone | The REST API's streaming mode (`Accept: text/event-stream`) feeds a `StreamProvider`. Falls back to polling every 5 s if streaming fails |
| **Our backend on Vercel** (`backend/`, Node) | Only what rules can't safely allow: online payments + points, friend requests, sending push, and the Gemini calls | Secrets (Gemini key, Paymob key, Firebase service account) **must not be in the app**: anyone can unzip an APK. Vercel hosts them as env vars, free, and each endpoint checks the caller's Firebase ID token |
| **Gemini** (via backend) | 1) "Suggest places": picks from **our** venues only. 2) "Who pays 0?": turns a sentence like "it's Sara's birthday" into a split rule | The AI suggests, the user confirms. The backend validates everything (unknown venue or person is dropped) and there is always a manual fallback |
| **Paymob** (test mode) | Card payments for deposits and shares | Egyptian payment gateway (EGP, cards, wallets). The **webhook** from Paymob goes to the backend, which marks the share paid and adds points in one atomic write. The phone can't fake it |
| **Cloudinary** | Profile, dish and venue photos (`image_picker` camera/gallery) | Firebase Storage needs the paid plan now; Cloudinary is free with an unsigned upload preset. Only the image URL is stored in the database |
| **FCM** (`firebase_core` + `firebase_messaging`) | Push for every outing event (invite, booking request, accepted, bill ready, payment to confirm, settled…) | See Part 2 |
| **Hive** | Offline cache of venues and menus; cart drafts | Explore works offline ("Offline" note) and an unfinished order survives closing the app (Lectures 5–6 pattern) |
| **SharedPreferences** | Session (token, uid, expiry), theme choice | Small key-value settings |
| **geolocator** | "Near me" on Explore, "Use my location" for a venue | The brief asks for one more device capability besides the camera |
| **flutter_dotenv** | `.env` holds public client settings (DB URL, API key, backend URL) | Lecture 6. Without `.env` the app runs on fake data |

### Things that are not from the lectures (and why)

| Not in the lectures | Why I used it |
|---|---|
| **A separate backend (Vercel serverless + Firebase Admin SDK)** | Payments, points and push need secret keys and must be trusted. A phone can't hold secrets, and rules alone can't verify a Paymob payment. The free Spark plan has no Cloud Functions, so Vercel does that job |
| **Gemini** (LLM) | Required by the brief (AI on app data); the lectures don't cover a specific LLM |
| **Paymob** | Real card flow in test mode; no real money |
| **Cloudinary** instead of Firebase Storage | Storage is no longer free for new projects |
| **SSE streaming** (REST streaming) | Lecture 7 reads with GET. Streaming gives true real-time without the Firebase SDK, and the brief needs a live StreamProvider |
| **geolocator** | The lectures hadn't covered GPS; followed the package docs |
| **Deep links from push** (`navigatorKey` + `routeFor`) | Tapping a push opens that outing / bill / booking, not just the app |
| Logout with `pushNamedAndRemoveUntil` (lecture: `pushReplacementNamed`) | Logging out from a deep page would otherwise leave pages under the sign-in screen |

---

## Part 2. Push notifications: what I did vs the lecture

**Same as Lecture 8 (the app side):** `firebase_core` + `firebase_messaging`, ask permission,
`getToken()`, `onMessage` (foreground), `onBackgroundMessage` (registered as in the lecture),
`onMessageOpenedApp` (tap while in background), `getInitialMessage()` (tap while closed).

**Different: who sends the push.** The usual class approach is one of these:
1. Send a test message by hand from the Firebase console (Messaging → paste the device token), or
2. Send from the app itself with the FCM server key (the old "legacy" HTTP API).

I didn't use them because:
- **Pushes must be automatic.** "Booking accepted" must go out the moment the manager taps Accept,
  to the right people only. A person typing in the console can't do that.
- **The legacy server-key API is shut down** (Google turned it off in 2024). The current FCM HTTP v1
  API needs a **service-account private key**. Putting that in the app would let anyone who unzips
  the APK send pushes to all users. So it lives only in Vercel.
- **The spark plan has no Cloud Functions**, so no database triggers. Instead the app calls
  `POST /api/notify` after each event. The backend checks the caller's ID token, checks they're allowed
  to trigger that event, finds the recipients' tokens in `users/{uid}/fcmTokens`, sends with the
  Admin SDK, writes the same entry to the in-app Notifications list, and deletes dead tokens.
- **Foreground:** a SnackBar with "Open" instead of `flutter_local_notifications` (one less
  package; local reminders were cut).

Flow: `phone action → DB write → app calls /api/notify → backend (Admin SDK) → FCM → other phones`.
Tapping the push → `routeFor(data)` → `/outing` (or `/bill`, `/manage/booking`, `/friends`) with the
outing id.

---

## Part 3. Devices and database

| Device | Account | Role |
|---|---|---|
| A: your Samsung phone (mirror it) | Youssef `youssef@5rooga.test` | member, organizer |
| B: emulator `Rooga_Manager` | Café Nile manager `nile@5rooga.test` | venue |
| C: emulator `Catalyst_Pixel7` | Sara `sara@5rooga.test` | second member |

The live database already has these accounts, the 6 venues and their menus. Keep it. Don't import
`build/fresh_database.json` the night before: that wipes everything and you'd have to recreate the
accounts. To prepare it:
1. Sign in on all three devices and **allow notifications**.
2. **Clean old outings:** on A, open each old test outing → Edit outing → Cancel outing. On C,
   decline stray invites. Home should be empty and calm.
3. **Dish photos:** on B, Menu tab → tap each dish → Gallery → Pictures › 5rooga → Save dish.
4. **Optional, so "Use points" shows:** Firebase console → Realtime Database → `loyalty/<Youssef's
   uid>/points` = `240`.
5. Open `https://5rooga-app-backendd.vercel.app/api/health`: must show firebase, gemini, paymob `true`.

---

## Part 4. The demo flow: what to do and what you should see

| # | Who | Do | Expected |
|---|---|---|---|
| 1 | A | Profile → Sign out → sign in (try an empty email first) | Field error, then Home. Session survives closing the app |
| 2 | A | Profile → Add photo (gallery), Edit profile | Photo uploads (Cloudinary), shows on profile |
| 3 | A | Explore → search, filters, price chips, **Near me** | List filters; distances appear (GPS) |
| 4 | A | Open Café Nile | Menu by section with photos, 200 EGP deposit, "order ahead" |
| 5 | A | Home → **New outing**: name, date/time in working hours, tap **Sara** | — |
| 6 | A | **Suggest places** → "something active and cheap for 5 friends on Friday" | Up to 3 of our venues, a reason each (AI). Then pick Café Nile only → create |
| 7 | C | (5rooga in background) | **Push "You're invited"**; invite on Home without refresh → **Join** |
| 8 | A + C | Order from the menu, Sara adds one **shared** dish, Confirm my order | When both are in, both phones move to "Waiting for Café Nile to accept" by themselves |
| 9 | B | (press Home first on A) | **Push "New booking request"** on B; request on top of Bookings |
| 10 | B | Open it → Accept → table 7 → Accept booking | — |
| 11 | A | | **Push "Booking accepted"**; tap it → opens **that outing** at Deposits |
| 12 | A | Pay my deposit → Card → Pay 200 EGP. Paymob test card `5123 4567 8901 2346`, `Test Account`, CVV `123`, any future date | Status changes to paid by itself (webhook) |
| 13 | C | Pay my deposit → InstaPay | "InstaPay pending · venue to confirm"; **push "Payment to confirm"** on B |
| 14 | B | Confirm InstaPay → Yes, received | All phones: **Booked**; push "Payment confirmed" on C |
| 15 | A | Add to the bill → one more dish | B's kitchen list shows it at once |
| 16 | B | Mark served on some dishes | A sees "served" live |
| 17 | A | View bill | Items, service 12%, VAT 14%, deposits paid, Left to pay, split bar; tap a name → "How it splits" |
| 18 | A | Who pays 0? → "It's Sara's birthday, she doesn't pay" → Suggest | "Here's what I understood": Sara 0 (Birthday). **Close without Apply** |
| 19 | A | Close the bill | **Push "The bill is ready"** on C and B; B's kitchen list says Bill closed, no buttons |
| 20 | A | Use points on → Pay → Card (test card) | "Paid … EGP by card", points earned (1 per 10 EGP); Rewards shows history |
| 21 | C | View bill → Change → Cash → Yes, cash | "Cash pending"; push to B |
| 22 | B | Payments → Confirm cash → Yes, received | Every phone: **Settled**; **push "Bill settled"** |
| 23 | laptop | Firebase console → `outings/<id>` | `status: settled`, `closedBill`, `paymentStatuses` |

Fallbacks: AI busy → Retry once, then "Pick places yourself" / "Or choose yourself". Paymob hangs →
Cancel, pay by InstaPay or cash. No push → show the Notifications screen (the bell). Wi-Fi blocks
live updates → use your phone's hotspot on all devices.

---

## Part 5. Testing push notifications tonight

1. All three devices signed in; notifications allowed (Android asks on first sign-in; on the
   emulators it's already granted).
2. **Background test:** on C press Home. On A create an outing inviting Sara. → C shows
   "You're invited" in the notification shade within a few seconds. Tap it → that outing opens.
3. **Foreground test:** keep B open on Bookings. Both members confirm orders. → B shows a SnackBar
   "New booking request" with **Open**, and the bell badge goes up.
4. **Closed test (the important one):** on A, swipe 5rooga away from recent apps. On B accept the
   booking. → A gets "Booking accepted"; tap → the app starts and opens that outing.
5. If nothing arrives: check the device has internet, notifications aren't blocked for 5rooga in
   Android settings, and sign out + sign in once (this saves a fresh push token). The in-app
   Notifications list still fills even when a push is lost.
