# Change requests

Changes asked for after the first full build (Nov 13, 2026). Built on Nov 13 except #5 (needs the
icon image). Known small gap: the Friends list shows name and photo, not the @username.
Each item: what you asked for, what it means in the app, and what has to be decided or checked.
Status: 📝 to do · 🔨 in progress · ✅ done.

| # | Change | Status |
|---|---|---|
| 1 | Venue managers don't sign up; the admin creates their accounts, and every venue has a manager | ✅ |
| 2 | Dark mode only (remove light mode) | ✅ |
| 3 | Unique username at sign-up; friend requests by username that both people accept | ✅ |
| 4 | Remove "Theme preview" from Profile | ✅ |
| 5 | New app icon | 📝 |
| 6 | Redesign sign in / sign up (friendlier, better looking) | ✅ |
| 7 | No first screen asking "venue manager or friend group" | ✅ |
| 8 | Richer Edit profile | ✅ |
| 9 | AI suggestions don't work | ✅ |
| 10 | Notifications get their own screen; the Inbox tab is replaced by another screen | ✅ |
| 11 | Friends list in Profile: see friends, remove a friend, block someone | ✅ |
| 12 | 12-hour times with AM / PM everywhere | ✅ |
| 13 | Venue working hours; booking requests outside them are rejected automatically | ✅ |
| 14 | Make the full workflow (including payments) testable | ✅ |
| 15 | Bug: "Unhandled Exception: Request aborted" in the log when a live stream closes | ✅ |
| 16 | Friend search by part of a name or username, as you type | ✅ |
| 17 | Fresh test data: a tool that builds a clean database (6 venues, a manager each) | ✅ |
| 18 | AI suggestions fail with error 404 | ✅ |
| 19 | Payment options: cash, InstaPay, card (Visa) through a payment gateway | ✅ |
| 20 | Pay only after the venue accepts the booking | ✅ |
| 21 | Push notifications don't arrive | ✅ |
| 22 | Profile: change password inside the app, and a better Profile tab | ✅ |
| 23 | Profile shows the wrong username | ✅ |
| 24 | Venue managers get no notifications | ✅ |
| 25 | Manager's Venue settings: "Your account" card at the top | ✅ |
| 26 | AI still says "model wasn't found (Google 404)" | ✅ |
| 27 | Card payment fails (backend 502 from Paymob) | ✅ |
| 28 | Venue payment policy: pay at the venue, deposit, or full payment before the booking | ✅ |
| 29 | Members choose how to pay first: InstaPay, card, or cash at the venue (when allowed) | ✅ |
| 30 | Sign-in first, with "Don't have an account? Create new account" opening a separate sign-up screen | ✅ |
| 31 | First sign-in after sign-up: fill your profile, mobile number required | ✅ |
| 32 | Notifications: "Mark all as read" instead of "Send test notification" | ✅ |
| 33 | AI suggestions: "The AI took too long to answer" | ✅ |
| 34 | Order review leaves out your part of shared dishes someone else added | ✅ |
| 35 | Venue gets no notification when a member sends a deposit by InstaPay | ✅ |
| 36 | Not every member gets "Bill settled" | ✅ |
| 37 | Manager's bell count doesn't update live on a new request | ✅ |
| 38 | When deposits are more than the bill, the venue owes money back: show it clearly | ✅ |
| 39 | Outing page after settling: "you get money back" and a done seat, not "you pay once the bill is closed" | ✅ |
| 40 | Settled booking still offers "Mark served" in the kitchen list | ✅ |

---

## 1. Venue manager accounts come from the admin

**Asked:** venue managers don't sign up. The admin gives them an account. Every venue is linked to a
manager.

**What changes**
- Remove the manager sign-up path and the "claim or create a venue" setup screen.
- The admin (you) creates each manager account in the Firebase console: Authentication → Add user, then
  in the Realtime Database set `users/{uid}/role = "manager"` and `venueManagers/{venueId} = uid`.
  A short step-by-step goes in the README. (Optional later: a small admin script in `tool/`.)
- After sign-in the app reads the role and opens the member tabs or the manager screens.
- Every venue has a manager, so the "venue with no manager" code goes: automatic booking, the
  organizer confirming cash (`OrganizerCashCard`), and the matching rules and backend branches.
  This makes the code smaller.
- Update the security rules so nobody can make themselves a manager or claim a venue from the app.

**To check:** the seed venues need a manager each for the demo (at least Café Nile).

## 2. Dark mode only

**What changes:** the app always uses the dark theme. Remove the light theme, the theme switch in
Profile and the saved theme setting. Update CLAUDE.md ("every screen must work in both light and dark
mode" becomes dark only) and the tests that run in light mode.

## 3. Usernames and friend requests

**Problem found (Nov 13):** adding a friend doesn't work. Friend codes are only written when an
account's profile is first created; accounts made before the rules were published (or before the
code index existed) have no code anyone can find. Friendship is also one-way today. This whole path
is replaced below, so it isn't patched.

**Asked:** a unique username at sign-up; add friends by username; the other person gets a
notification "X sent you a friend request"; when they accept, **both** are friends.

**What changes**
- Sign-up asks for a username: 3–20 characters, lowercase letters, numbers and `_`, checked as you
  type ("taken" / "available"). Stored at `users/{uid}/username` plus an index
  `usernames/{username} = uid`; a security rule makes the index first come, first served, so two
  people can't take the same name.
- **Add friend:** type a username, see the match (name and photo), tap **Send request**.
- **Friend requests:** stored at `friendRequests/{toUid}/{fromUid}`. The other person gets an
  in-app notification and a push ("Sara sent you a friend request") with **Accept** / **Decline**.
- **Accept** makes the friendship two-way: `users/A/friends/B` and `users/B/friends/A` are written
  together. That write touches someone else's data, so it goes through the backend
  (`POST /api/friends/accept`), which checks that the request exists first. The same endpoint sends
  the "accepted" notification back to the sender.
- Friend codes are removed (model, API, rules, Profile card, tests).
- Existing accounts without a username are asked to pick one the next time they open the app.

**Defaults:** search by exact username only; a pending request can be cancelled by the sender; you
can't send a request to someone who blocked you (#11) — they simply don't show up.

## 4. Remove Theme preview from Profile

Remove the Profile entry, the `/dev/theme` route and `lib/screens/dev/theme_preview_screen.dart`,
plus its test. CLAUDE.md's folder list is updated.

## 5. New app icon

**Needs from you:** the icon image (a square PNG, 1024 × 1024, no text), or ask me to design one in
the Ledger style (deep teal, ticket cut, "5").
**How:** either by hand (Android `mipmap-*` sizes + adaptive icon, iOS `AppIcon` set), or with the
`flutter_launcher_icons` dev package, which needs your OK because it's a new package.

## 6. Better sign in / sign up screens

**Asked:** more user friendly and better looking.
**Plan:** one screen with a clear header (logo + "Split the bill, not the friendship" style line),
Sign in / Create account as a SegmentedButton, large fields with icons, show/hide password, inline
error messages, "Forgot password?" (Firebase sends the reset email), a loading state on the button,
and a friendly error when there's no internet. Sign-up asks for name, username (#3), email and
password. Matches the Ledger design and the screenshots in `design/`.

## 7. No "manager or friend group" first screen

**What changes:** the app opens straight to sign in. Members create an account there; managers just
sign in with the account the admin gave them (#1). The app picks the right home from the role.
**Demo mode (no keys):** the sign-in screen shows two small "Try the demo as Youssef" /
"Try the demo as Café Nile" buttons instead, so the demo still works without a database.

## 8. Richer Edit profile

**Today:** only the name and the photo.
**Proposed fields:** name, username (#3), photo, phone number (optional), bio / one line about you,
favourite kinds of places (cafés, padel, bowling, escape rooms...), and dietary notes (vegetarian,
no pork...). The favourites can feed the AI venue suggestions (#9), which makes the AI use real
member data. Email stays read-only; "Change password" sends a reset email.
**To decide:** which of these you want (default: all of them).

## 9. AI suggestions don't work

**Checked on Nov 13:**
- The backend answers: `/api/health` shows Gemini and Firebase as set up.
- The AI endpoint is up and correctly refuses a request without a sign-in token (401).
- Vercel shows **no AI errors** in its logs, so the app's requests probably never reach the backend.

**Likely causes to check, in order**
1. The app was started before `BACKEND_URL` was added to `.env`. `.env` is packed into the app when
   it's built, so a hot reload isn't enough: stop the app and run it again.
2. The app was in demo mode (no `DATABASE_URL` / `FIREBASE_API_KEY`), where AI is off by design.
3. The Gemini model name or key is refused by Google (would show as a 502 in the Vercel logs).

**Fix:** reproduce on the phone with the logs open, fix the cause, and make the error message in the
app say which of these happened.

## 10. Notifications screen, and a new tab instead of Inbox

**What the Inbox is today:** not messaging. It has two parts:
- **Needs you:** things waiting for you (an invite to answer, a vote, your order, a deposit or
  payment).
- **Updates:** the notifications (booking accepted, bill closed, cash confirmed...).

**Asked:** notifications open their own screen, and the Inbox tab is replaced by something else.

**Plan**
- New **Notifications** screen, opened from a bell icon (with an unread badge) in the Home app bar.
  Tapping a push notification opens the outing it's about, as now; the Notifications screen lists
  them all.
- "Needs you" moves to the top of **Home** (it already shows the most urgent things).
- The Inbox tab becomes an **Outings** tab: all your outings, split into Upcoming and Past, with
  search. Past outings show what you paid, so it doubles as a history.

**To decide:** Outings tab [default], or something else (for example Friends).

---

## 11. Friends list in Profile (remove, block)

**Asked:** see your friends, remove a friend, or block someone, from the Profile section.

**What changes**
- Profile gets a **Friends** row ("12 friends") that opens a Friends screen: the list (photo, name,
  username), plus a **Requests** section on top for pending requests (#3).
- Each friend has a menu: **Remove friend** (removes it on both sides, through the backend) and
  **Block** (also removes the friendship).
- Blocked people are stored at `users/{uid}/blocked/{otherUid}`. A blocked person can't find you by
  username, can't send you requests and can't invite you to outings. A **Blocked** section lets you
  unblock.
- Each of these asks for confirmation first.

## 12. 12-hour times with AM / PM

**Asked:** no 24-hour times; the user picks AM or PM.

**What changes:** every time shown in the app uses the 12-hour format ("8:30 PM"), and every time
picker (New outing, Edit outing, venue hours in #13) is the 12-hour picker with AM / PM.
Times are still stored the same way in the database, so nothing else breaks.

## 13. Venue working hours, outside hours rejected automatically

**Asked:** the venue manager sets working hours; any booking outside them is rejected automatically.

**What changes**
- Venue settings get **Working hours**: for each day, open / closed and an opening and closing time
  (12-hour, AM / PM). Late nights are allowed ("6:00 PM – 2:00 AM" runs past midnight).
- Stored at `venues/{venueId}/hours/{mon..sun} = {open: "18:00", close: "02:00"}` (or closed).
- The venue page in Explore shows the hours and "Open now" / "Closed".
- On **New outing**, places that are closed at the chosen time are marked "Closed then", and you
  can't send a booking request for that time.
- If a request still arrives outside the hours (for example the hours changed in between), the
  backend rejects it automatically with the reason "Outside working hours", and the organizer gets
  the usual "Booking rejected" notification.
- A pure function `isOpenAt(hours, dateTime)` in `lib/logic/` (and the same check in the backend),
  unit-tested for normal days, past-midnight hours and closed days.

**Default:** the seed venues get sensible hours (cafés 9 AM – 1 AM, padel 7 AM – 12 AM...).

## 14. Testing the full workflow, including payments

**Today:** the workflow can't be tested end to end because adding friends fails (#3), and payments
can't be tried yet.

**After #1 and #3** the full test is: two members who are friends, plus the Café Nile manager.
Online payment is simulated (no real money), so it only needs the backend, which works now.
**To do then:**
- Write a step-by-step test in `docs/live-checks.md`: invite → vote → order → book → close bill →
  one pays online with points, one pays cash → manager confirms → settled.
- Add a small `tool/` script that creates the test accounts and the Café Nile manager in the test
  database, so the test can be repeated quickly.

---

## 15. Bug: unhandled "Request aborted" when a live stream closes

**Seen Nov 13 on the phone log:** when the app leaves an outing (or the stream restarts), pending
database reads are cancelled and Dart prints `Unhandled Exception: ClientException: Request aborted
by abortTrigger` with the full request address. That address includes the user's sign-in token, so
the debug log shows it.
**Fix:** catch the cancellation where the read is started (it's expected, not an error), and never
print request URLs that carry `?auth=`. Add a test that closing a stream logs no error.

---

## Findings from testing on Nov 13 (#18-#25)

Found while testing on the phone and the emulator with the fresh database. Nothing here is
built yet.

## 18. AI suggestions fail with error 404

**Seen:** "Suggest places" (and possibly "Describe it") shows an error with 404.
**Likely causes, to check in the Vercel logs first:**
1. Google answers 404 "model not found": the model name isn't available to this key. The default
   is now `gemini-flash-latest`; if `GEMINI_MODEL` is set in Vercel to an old name, remove it or
   set a current model.
2. "Describe it" answers 404 `NOT_FOUND` when the outing isn't in the database (e.g. an outing
   from before the fresh import).
**Fix:** find which one in the logs, fix it, and make the app's message say which cause it was.

## 19. Payment options: cash, InstaPay, card (Visa)

**Today:** "online" payment is simulated (no money moves); cash is confirmed by the manager.
**Asked:** real payment options: cash, InstaPay and card (Visa / Mastercard) through a payment
gateway.
**To decide (default in brackets):**
- Gateway: [Paymob in **test mode**, an Egyptian gateway that supports cards and wallets]. Live
  payments need a registered business, so a course project stays in test mode with test cards.
- InstaPay has no public API for apps: [show the venue's InstaPay address and let the member
  mark "Paid by InstaPay", which the manager confirms like cash].
**Decided (Nov 13):** Paymob in **test mode** (sandbox; no real money). The user approved the
`url_launcher` package to open Paymob's checkout page. InstaPay is confirmed by the venue like cash.

**What changes:** a payment method choice on the bill (Cash · InstaPay · Card); card payments
open the gateway's checkout page and the backend confirms them through the gateway's callback
(webhook) before marking the share paid; points stay for card payments only. Gateway keys live in
Vercel env vars only.

## 20. Pay only after the venue accepts the booking

**Asked:** the venue must accept the booking before anyone pays.
**Today:** deposits are paid before the booking request goes to the venue (the deposits step
comes first).
**What changes:** the order becomes request → venue accepts → deposits (if the venue takes one)
→ booked. Paying a deposit or a share is impossible while the booking is waiting or rejected.
This changes the outing status flow (app, backend and rules) and its tests.

## 21. Push notifications don't arrive

**Seen:** no push on the phone. (The emulator can't receive pushes at all: its Google Play
services crash with "NetworkCapability 37 out of range" — use the phone for push tests.)
**To check:** that the phone saved its token (`users/{uid}/fcmTokens` in the database), that
notification permission is allowed in Android settings, that the backend sends (Vercel logs for
`/api/notify`), and that the event really targets that phone's user (the sender never gets their
own notification).
**Fix:** whatever the check finds, plus a "Send me a test notification" button on Profile for
debugging.

## 22. Change password in the app, and a better Profile tab

**Asked:** the password can't be changed in Profile; the Profile tab needs enhancement.
**What changes:**
- **Change password** in Profile: current password, new password, confirm (Firebase Auth REST
  `accounts:update` after re-checking the current password), with clear errors. "Forgot
  password" stays on the sign-in screen.
- **Profile tab redesign:** a header card (photo, name, @username, member since), the points
  card, then grouped sections: Account (Edit profile, Change password), Friends (count, requests
  badge), Rewards, About (app version), Sign out. Matches the Ledger design.

## 23. Profile shows the wrong username

**Seen:** the @username in the Profile tab is wrong.
**To check:** whether Profile shows the database `users/{uid}/username`, a demo value, or a
leftover from the previous account (the provider not reloading after signing in as someone
else).
**Fix:** show the signed-in user's real username, with a test that signs out and in as another
person.

## 24. Notifications for venue managers

**Asked:** managers get no notifications.
**Today:** managers have no Notifications screen (decision 16) and see booking requests and cash
to confirm only in Bookings.
**What changes:** a Notifications screen (bell) for managers too, and pushes for: new booking
request, a member cancelled, cash to confirm, bill closed, outing settled.

## 25. "Your account" on top of the manager's settings

**Asked:** in the manager's Venue settings, the "Your account" card should be the first thing on
the screen.
**What changes:** move the card to the top, above the venue details and working hours.

---

## Findings from testing on Nov 14 (#26-#32)

## 26. AI: "model wasn't found (Google 404)"

**Seen:** "The server's AI model wasn't found (Google 404)". The backend tried
`gemini-2.5-flash` and `gemini-2.0-flash` and Google answered 404 for both, so those names aren't
available to this key any more.
**Fix:** when a model gives 404, ask Google which models this key can use (`models.list`), pick
the newest "flash" model that supports `generateContent`, and remember it while the server runs.
`GEMINI_MODEL` stays optional. The log says which model answered.

## 27. Card payment fails (502)

**Seen:** `/api/payments/paymob/start` answers 502 `PAYMOB_FAILED`: Paymob refused to create the
test payment.
**Likely cause:** we send placeholder billing data (`NA` for email and phone), which Paymob
rejects. **Fix:** send the member's real email and mobile number (#31 makes the mobile required),
include Paymob's own reason in the error the app shows (no secrets), and check the intention
response fields against the live sandbox.

## 28. Venue payment policy

**Asked:** the venue manager chooses whether guests pay nothing before the booking, a deposit, or
the whole amount, and the payment flow follows that choice.
**What changes:** Venue settings gets **Payment before the booking** with three options:
- **Pay at the venue** (no prepayment): after the venue accepts, the outing is booked; everyone
  pays at the end (cash, InstaPay or card).
- **Deposit**: a fixed amount per person (as today) after the venue accepts.
- **Full payment**: after the venue accepts, each person pays their whole share of the pre-order
  (their items + their part of shared items, service and VAT) before it's booked. At the end
  only extras ordered at the table are left to pay.
Stored at `venues/{id}/paymentPolicy` (`none` | `deposit` | `full`) with `deposit` for the amount.
Explore and New outing show the policy ("Pay at the venue", "100 EGP deposit", "Pay in full
before").

## 29. Choose how to pay first

**Asked:** members are asked first how they want to pay: InstaPay or card — or cash at the venue
when the venue doesn't require payment before the booking.
**What changes:** when a payment is due (deposit, full prepayment or the final bill), the member
first picks the method: **Card** (Paymob test checkout), **InstaPay** (venue confirms) or **Cash at
the venue** (only offered when the venue's policy is "Pay at the venue", or for the final bill).
Then the matching screen opens.

## 30. Sign-in screen first

**Asked:** the first screen is a sign-in screen; at the end of the sign-in card a link "Don't have
an account? Create new account" opens a separate sign-up screen. The current create-account look
should change.
**What changes:** `/auth` shows only sign-in (email, password, Forgot password?, Sign in, the
link). A new sign-up screen (name, username with availability, email, password, confirm
password, "Already have an account? Sign in"). Ledger design, friendly header. Demo buttons stay
on the sign-in screen in demo mode only.

## 31. Complete your profile after the first sign-up

**Asked:** right after creating an account and signing in for the first time, a screen asks the
member to fill their profile; the mobile number is important so the venue manager can call them
on the day (late or to confirm).
**What changes:** a "Complete your profile" screen after sign-up: photo (optional), mobile number
(required, Egyptian format e.g. 01xxxxxxxxx), favourite places and dietary notes (optional).
Members can't continue without a valid mobile. The venue manager sees each member's name and
mobile on the booking detail with a **Call** button (opens the phone dialer). The mobile is stored
at `users/{uid}/phone` and readable by the manager of a venue the member booked.

## 32. "Mark all as read" in Notifications

**Asked:** replace "Send me a test notification" with **Mark all as read**.
**What changes:** the Notifications screen's top-bar action marks every update as read (the
unread badge goes to 0). The test-push endpoint stays in the backend for debugging, without a
button.

---

## Findings from testing on Nov 14, after round 3 (#33-)

Testing continues; more findings will be added here. Sign-in, the managers and the new database
work.

## 33. AI suggestions: "took too long to answer"

**Seen:** "Suggest places" now shows "The AI took too long to answer" (the 404 from #26 is gone,
so a model is found).
**Likely causes, to check in the Vercel logs (`Gemini answered with` / `Gemini picked model`):**
1. The model picked is a "thinking" model (e.g. gemini-2.5-flash thinks by default), which can
   take longer than the server's 15 s limit.
2. The first request after a deploy wastes time: one 404, then `models.list`, then the retry,
   all inside the same 15 s.
3. The Vercel function's own time limit (10 s on the free plan by default) cuts it off first.
**Fix:** turn thinking off for these short JSON answers (`thinkingConfig: { thinkingBudget: 0 }`),
make sure the picked model is remembered, set the function's `maxDuration` so Vercel doesn't stop
it early, and keep the app's wait a little longer than the server's.
**Found on Nov 22:** this key has no `gemini-flash-latest` or 2.5 models (404), the newest listed
model (`gemini-3.8-flash`) was often busy (503), and the SDK's own retries plus default (high)
thinking used up the time. **Done:** thinking MINIMAL, then LOW (never the default); each model
gets 9 s and no hidden retries; busy, over-limit or slow models pass to the next; the best few
models from `models.list` are tried and the one that answers is remembered; a busy model gets one
more try; errors name the models tried. Vercel allows 30 s, the server 25 s, the app 30 s.
Checked on the phone: Suggest places and Who pays 0? both answer.

---


## Findings from the 3-device test on Nov 22 (#34-#37)

Full pipeline tested live: Omar (phone) created "Team dinner" at Café Nile and invited Youssef
(emulator 5554); both ordered (a shared Mezze platter); the request reached the Café Nile manager
(emulator 5556), who accepted at T4 and saw both mobiles with Call; both paid deposits by InstaPay
and the manager confirmed (Booked); the manager marked dishes served and Youssef saw it live; Omar
closed the bill (761 + 91 service + 119 VAT − 400 deposits = 571 EGP: Omar 254, Youssef 317);
Youssef paid cash, Omar InstaPay, the manager confirmed both and it settled on all three devices.
Live updates arrive within a few seconds.

## 34. Order review leaves out shared dishes others added

**Seen:** Youssef shared a Mezze platter (240 EGP). Omar's order review showed only his own
236 EGP (≈ 301 EGP with service and VAT), and the outing card said "Your order · 285 EGP" for
Youssef without his shared half. The real split is right (Omar's share was 454 EGP including
120 EGP of the Mezze); only these estimates leave it out.
**Fix:** count your equal part of every shared dish in the review and the order card.

## 35. No notification for InstaPay deposits

**Seen:** when Omar and Youssef tapped "Yes, I sent it" for their deposits, the manager got no
"Payment to confirm" notification (it did for the final payments, and for a deposit on Nov 14).
**Fix:** check the deposit path sends the notify event (cashPending for deposits).

## 36. "Bill settled" didn't reach every member

**Seen:** Omar got "Bill settled"; Youssef (who paid cash, confirmed last-but-one) did not.
**Fix:** check who the settled event goes to when the venue confirms the last payment.

## 37. Manager's bell count

**Seen:** the Bookings bell stayed at "2 unread" when the new request arrived, although the
Notifications list had it. **Fix:** refresh the unread count when a notification arrives.

---
## 38. Deposits bigger than the bill

**Seen (Nov 22, "Check run"):** the meal came to 381 EGP but 400 EGP of deposits were paid.
The bill showed "Left to pay −19 EGP"; Youssef (half a portion of fries, 40 EGP) showed
"Not paid · −160 EGP" and "Nothing to pay"; the manager saw "−19 EGP still due" and, after
settling, "Youssef · not paid · −160 EGP". It settled correctly, but nobody is told that the venue
owes Youssef 160 EGP back.
**Fix:** a share below 0 reads "Café Nile owes you 160 EGP" (member) and "Give Youssef 160 EGP
back" (manager), with no "Not paid" chip; "Left to pay" never shows a negative number (0, plus
"Venue owes back 19 EGP").

---

## 39. Outing page after settling, when the venue owes you money

Seen on Dec 5 (Youssef, "Check run", settled). The bill page is right ("Café Nile owes you
160 EGP"), but the outing page still says "You pay once the bill is closed" under "−160 EGP",
and Youssef's seat in the table scene shows the waiting clock instead of a done mark.
**Fix:** once the bill is closed, a share below 0 reads "Café Nile gives you 160 EGP back" (0:
"Your deposit covers it. Nothing to pay."), the card uses the closed bill's numbers like the bill
page, and the seat shows the done mark. Test: `test/screens/owed_back_outing_test.dart`.

---

## 40. Settled booking still offers "Mark served"

Seen on Dec 5 (manager, "Check run", settled). The kitchen list still reads "0 of 2 served"
with active **Mark served** buttons, although the bill is closed and paid.
**Fix:** once the bill is closed the kitchen list is read-only: the header reads "Bill closed",
there are no buttons, served dishes keep their mark, and `markServed` ignores late taps.
Test: `test/screens/venue_test.dart` (#40).

## 41. AI suggestions fail: the server keeps asking models that are gone ✅

Seen on Dec 5 (emulator, Suggest places). The error listed eight models: the three fixed names
gave 404 every time, the newer ones were busy, over their limit or slow (9 s each), so the 25 s
ran out. The message itself listed model names, which looks technical.
**Fix (`backend/lib/gemini.js`):** a cold start reads Google's model list first and tries its
best flash models instead of the fixed names (those are only used when the list can't be read).
The server remembers while it runs: the model that answered last (asked first), models that gave
404 (never asked again), models over their limit (rest for a minute) and thinking settings a model
refused. Each model gets 12 s. Messages are plain ("The AI is busy right now. Try again in a
minute."); which models were tried goes to the Vercel log.
Tests: `backend/test/gemini.test.js`, `test/screens/suggest_places_test.dart`.

---

## Suggested order

1. #4 Remove Theme preview and #2 Dark mode only (small, removes code).
2. #1 + #7 Admin-made manager accounts and no role screen (they change the same files).
3. #3 Usernames and friend requests, then #6 the new sign in / sign up (it uses usernames).
4. #11 Friends list with remove and block.
5. #14 Test the whole workflow end to end, including payments.
6. #12 12-hour times, then #13 working hours.
7. #10 Notifications screen + Outings tab.
8. #8 Richer profile, then #9 AI (the profile data can feed the AI).
9. #5 App icon (when the image is ready).

Every step ends with `dart format .`, `flutter analyze`, `flutter test`, and an update to
`docs/requirements.md` if a course row is affected (the course needs registration: members still
sign up, so B1 stays met).
