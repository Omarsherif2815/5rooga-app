# 5rooga: demo script

Draft for the Dec 15 presentation (live demo with two accounts). About 10 minutes. It runs one
outing from "New outing" to **Settled** in live mode, so the examiners see two accounts working on
the same data in real time.

> **User: final edit.** Rehearse it twice, record a backup video, and fix any wording that doesn't
> match what you see on screen.

## Cast and devices

| Device | Account | Role in the demo |
|---|---|---|
| A: your Android phone (screen mirrored) | Youssef, `youssef@5rooga.test` | member, the organizer |
| B: emulator on the laptop | the Café Nile manager (e.g. `nile@5rooga.test`) | venue manager |
| C: second emulator or phone (optional) | Sara, `sara@5rooga.test` | second member |

The two required accounts are the member (A) and the manager (B). Sara (C) makes the split
interesting (two people, a birthday rule). With only two devices: do Sara's steps on device B
signed in as Sara, then **Profile → Sign out** and sign in as the manager before step 7.

Passwords are given to the examiners outside the repo.

## Before the presentation

1. **Day before:** run the whole script once; try both AI prompts below (Gemini free tier).
2. Youssef and Sara are friends (a friend request sent and accepted), and the admin has made
   the Café Nile manager's account. Optional: in the console set `loyalty/<Youssef's uid>/points` to `240`, so the
   numbers match the reference example.
3. `.env` on the laptop has `DATABASE_URL`, `FIREBASE_API_KEY`, `BACKEND_URL` and the two
   Cloudinary values. Build with `flutter run` on each device (on Windows with
   `GRADLE_USER_HOME=C:\g`).
4. **One minute before:** open `<BACKEND_URL>/api/health` in a browser. It wakes the Vercel
   function (the first call after a quiet period is slow) and must show `firebase: true` and
   `gemini: true`.
5. Sign in on every device. Allow notifications on device A. Cancel old test outings (Edit
   outing → Cancel outing) so Home is clean.

## The demo

**1. Accounts and profile (A, 30 s)**
- Show the sign-in screen → sign in (validation: an empty email shows a field error).
- Profile: photo (camera or gallery), **Edit profile**, the username, Friends (requests to accept or decline).

**2. Find a place (A, 1 min)**
- Explore: search, kind and price filters, **Near me** (distance in km).
- Open Café Nile: menu by section, with photos.

**3. Plan the outing with AI (A, 1 min)**
- Home → **New outing**. Name `Friday at Café Nile`, pick a date, tap **Sara** under "Who's coming?".
- Tap **Suggest places**, type `Something active and cheap near Zamalek` → **Suggest**: up to 3 of
  our venues with a reason. Show that **Pick places yourself** is always there.
- Under "Where?" pick only **Café Nile** → **Create outing**.

**4. Real time (C, then A, 1 min)**
- Device C: without refreshing, the invite appears on Sara's Home. **Join**.
- Both: **Order from the menu**, add dishes (Sara adds one dish with **Share with the table**),
  **Confirm my order**. When the second order is confirmed, both phones move to **Deposits** by
  themselves.

**5. Deposits online (A and C, 1 min)**
- Each taps **Pay my deposit** → **Pay 200 EGP**. Point out "Demo payment: no real money moves."
- After the second deposit the outing moves on by itself: **Waiting for Café Nile**.

**6. Get ready for push (A, 10 s)**
- Press the phone's Home button on device A, so 5rooga is in the background during step 7.

**7. The manager accepts (B, 1 min)**
- Device B: **Bookings** shows the request (the manager's live list). Open it → **Accept**, type
  `table 7` → **Accept booking**.
- Device A: the "Booking accepted" notification arrives; tap it: the app opens **that outing**,
  "You are booked at Café Nile · Your table: table 7". The update is also on the Notifications screen (the bell on Home).

**8. At the table (A and B, 1 min)**
- Device A: **Add to the bill**, add one more dish.
- Device B: the booking's **Kitchen order** card shows it at once; switch it to **Served**.

**9. The bill and the AI split rule (A, 1.5 min)**
- Device A: **View bill** → itemised bill, service 12%, VAT 14%, deposits, "Left to pay", the split
  bar with each person's colour.
- Exceptions → **Review** → **Describe it**: `It's Sara's birthday, she doesn't pay` → the preview
  says Sara pays 0 (Birthday). Explain: the AI only suggests; nothing changes until **Apply**, and
  the manual list under "Or pick people" does the same by hand.
- So that both payment kinds can be shown next, close the sheet **without** applying. (In the
  rehearsal, also try **Apply** once: the bill splits again and Sara's share becomes 0.)
- Tap a name for "How it splits", then **Close the bill**.

**10. Pay online with points (A, 1 min)**
- Payment panel: **Online**, use points (blocks of 100 = 10 EGP off) → pay. "Paid online", points
  earned (1 per full 10 EGP). Open **Rewards** from the points card: the new entries.

**11. Cash and settled (C and B, 1 min)**
- Device C (Sara): **Cash** → "Cash pending · venue to confirm".
- Device B: the booking's Payments → **Confirm cash** → **Yes, received**.
- After the last payment every phone shows **Settled**.

**12. Wrap-up (30 s)**
- Show the same outing in the Firebase console (`outings/<id>`), and say that online payments, deposits, points and notifications are written only by the backend (security rules); cash statuses are written by the member and the manager.

## If something goes wrong

| Problem | What to do |
|---|---|
| First backend call is slow | You forgot step 4: open `/api/health`, wait, try again. |
| The venue's Wi-Fi blocks the live streams (changes only appear after a restart) | Set `const useLiveStream = false;` in `lib/services/live_value.dart` and rebuild. Every page then reads the database every 5 seconds instead of keeping a stream open; the demo looks the same, just a few seconds slower. Better: bring a phone hotspot. |
| The AI times out or says it isn't set up | Use the manual way on the same sheet ("Or pick people" / "Pick places yourself"); that is the designed fallback. |
| No push arrives | Open the outing from Home and show the Notifications screen (the bell on Home); push is a live extra on Android only. |
| Online payment fails | Pay cash instead (no backend needed); the manager confirms it. |
| Nothing live works at all | Play the backup video. As a last resort rename your `.env` (e.g. to `.env.live`), copy `.env.example` to `.env` with every value empty and rebuild (the file must exist, it is an asset): the demo mode shows every screen with fake data (Youssef or Café Nile). |
