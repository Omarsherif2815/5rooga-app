# 5rooga: evaluation runbook (Tue Dec 15, 1:45 PM)

The evaluation is a **5-minute pitch** (the slides, with speaker notes) followed by a **15-minute
live demo**. The demo runs one outing from "New outing" to **Settled** on three devices, so the
examiners see three accounts working on the same data in real time.

## Cast and devices

| Device | Account | Role in the demo |
|---|---|---|
| A: your Android phone (screen mirrored) | Youssef, `youssef@5rooga.test` | member, the organizer |
| B: emulator `Rooga_Manager` on the laptop | Café Nile manager, `nile@5rooga.test` | venue manager |
| C: emulator `Catalyst_Pixel7` on the laptop | Sara, `sara@5rooga.test` | second member |

Passwords are given to the examiners outside the repo. With only two devices, do Sara's steps on
device B signed in as Sara, then **Profile → Sign out** and sign in as the manager before step 5.

## The evening before

1. **Install the current build on every device.** The emulators had an APK from Nov 23 until
   Dec 14; anything older than commit `c24bd56` misses #39–#41 (for example the kitchen list was not
   read-only after the bill was closed). Build once and install it everywhere:
   - `$env:GRADLE_USER_HOME='C:\g'; flutter build apk --debug`
   - `adb -s <device> install -r build\app\outputs\flutter-apk\app-debug.apk` (keeps the sign-in)
2. Rehearse the whole script once with a stopwatch, then **don't use the AI again until the
   demo**. Gemini's free tier ran out on Dec 14 after a few tries ("The AI is busy right now");
   the daily quota resets at 10:00 Cairo time, before the evaluation.
3. Clean the slate so Home is calm: cancel old test outings (organizer: **Edit outing → Cancel
   outing**) and decline stray invites such as "Test padel" and the booked "TEST" outing.
4. Optional, so "Use points" shows: in the Firebase console set `loyalty/<Youssef's uid>/points`
   to `240`.
5. Record a backup video of the full demo on the laptop.

## One hour before

1. Open `https://5rooga-app-backendd.vercel.app/api/health` in a browser: it wakes the backend and
   must show `firebase`, `gemini` and `paymob` all `true`.
2. Sign in on all three devices. Allow notifications on A and B. Charge the phone; bring a phone
   hotspot in case the room's Wi-Fi blocks live streams.
3. Open the slides in Present mode on the laptop; the speaker notes hold the script, about
   30 seconds per slide.
4. Put A on Home, B on **Bookings**, C on Home.

## The demo (15 minutes)

| Time | Step |
|---|---|
| 0:00 | 1. Accounts and profile |
| 1:00 | 2. Explore |
| 2:30 | 3. Plan the outing with AI |
| 4:30 | 4. Live: Sara joins and both order |
| 6:00 | 5. The venue accepts, push on A |
| 7:30 | 6. Deposits: card and InstaPay |
| 9:00 | 7. At the table |
| 10:00 | 8. The bill and the AI split rule |
| 12:00 | 9. Pay: card with points, cash, settled |
| 13:30 | 10. Under the hood |
| 14:30 | Buffer for questions |

**1. Accounts and profile (A, 1 min)**
- Show **Sign out**, then the sign-in screen: an empty email shows a field error; sign in.
- Profile: **Add photo** (camera or gallery), **Edit profile**, Friends, Rewards, and the
  **Light / Dark / System** theme switch (it is remembered on the phone).

**2. Explore (A, 1.5 min)**
- Search, kind filters (Restaurant, Café, Padel…), price (Budget / Mid / Treat), **Near me**
  (GPS distance), opening hours on every row.
- Open **Café Nile**: the menu by section, the 200 EGP deposit and "order ahead".

**3. Plan the outing with AI (A, 2 min)**
- Home → **New outing**. Name `Friday at Café Nile`, pick a date and an evening time inside the
  working hours (12 PM to 1 AM), tap **Sara** under "Your squad".
- **Suggest places** → type `something active and cheap for 5 friends on Friday` → **Suggest**:
  up to 3 of our venues with a reason each. Say: Gemini picks only from our own database; the
  backend drops anything that isn't a real venue. Show that **Pick places yourself** is always
  there.
- Close the sheet, pick only **Café Nile** under "Where?" → create the outing.

**4. Live: Sara joins and both order (C and A, 1.5 min)**
- C: the invite appears on Sara's Home without a refresh (and as a push). **Join**.
- Both: **Order from the menu**, add a dish each; Sara adds one dish as **shared**; **Confirm my
  order**. When the second order is in, both phones move to the **Request** step by themselves:
  "Waiting for Café Nile to accept the booking."

**5. The venue accepts, push on A (B and A, 1.5 min)**
- Press Home on A so 5rooga is in the background.
- B: a "New booking" push, and the request is at the top of **Bookings** (live list). Open it:
  the guests with a **Call** button, the kitchen list. **Accept**, table `7` → **Accept booking**.
- A: the "Booking accepted" push arrives; tap it and the app opens **that outing**, now at the
  **Deposits** step.

**6. Deposits: card and InstaPay (A, C and B, 1.5 min)**
- A: **Pay my deposit** → **Card** → **Pay 200 EGP**. Paymob's card page opens (test mode, no
  real money): Mastercard `5123 4567 8901 2346`, name `Test Account`, CVV `123`, any future
  expiry, the test OTP if asked. Back in the app the status changes by itself.
- C: **Pay my deposit** → **InstaPay** → "InstaPay pending · venue to confirm".
- B: the booking shows **Confirm InstaPay** → **Yes, received**. Every phone now shows **Booked**.

**7. At the table (A and B, 1 min)**
- A: **Add to the bill**, add one more dish.
- B: the kitchen list shows it at once; tap **Mark served** on a few dishes.

**8. The bill and the AI split rule (A, 2 min)**
- A: **View bill**: the items, service 12%, VAT 14%, deposits paid, "Left to pay", the split bar
  with each person's colour. Tap a name for "How it splits".
- **Who pays 0?** → in "Who pays 0, and why?" type `It's Sara's birthday, she doesn't pay` →
  **Suggest** → "Here’s what I understood": Sara pays 0 (Birthday). Say: the AI only suggests;
  nothing changes until **Apply**, and "Or choose yourself" does the same by hand. Close the
  sheet **without** applying, so Sara can still pay.
- **Close the bill** → **Close the bill**. On B the kitchen list now says "Bill closed" and has no
  buttons.

**9. Pay: card with points, cash, settled (A, C and B, 1.5 min)**
- A: **Use points** on → **Pay … EGP** → **Card** → Paymob test card again. Back in the app:
  "Paid … EGP by card", points earned (1 per full 10 EGP). Open **Rewards** from the points card.
- C: **View bill** → **Change** → **Cash** → **Yes, cash** → "Cash pending · venue to confirm".
- B: **Payments** → **Confirm cash** → **Yes, received**. Every phone shows **Settled**
  ("Everyone has paid. Settled.").

**10. Under the hood (laptop, 1 min)**
- Firebase console → `outings/<id>`: `status: settled`, `closedBill/shares`, `paymentStatuses`.
- Say: payments, points and notifications are written only by the backend; the security rules
  stop a phone from marking itself paid. Show the Notifications screen (the bell on Home).

## If something goes wrong

| Problem | What to do |
|---|---|
| First backend call is slow | Open `/api/health` in a browser, wait, then tap **Retry** in the app. |
| "The AI is busy right now" or "took too long" | Tap **Retry** once. Still busy: say it is Gemini's free tier and use **Pick places yourself** / "Or choose yourself": that is the designed fallback. |
| Explore shows "Offline" | Pull down to refresh. |
| The room's Wi-Fi blocks live streams (changes only show after a restart) | Switch all devices to your phone hotspot. Last resort: set `const useLiveStream = false;` in `lib/services/live_value.dart` and rebuild; pages then poll every 5 seconds. |
| No push arrives | Open the outing from Home and show the Notifications screen; the live update still happened. |
| Paymob page fails or hangs | **Cancel** next to "Finish paying on the card page", then pay by InstaPay or cash; the manager confirms it. |
| Nothing live works | Play the backup video. |
