# Live checks

Steps only you can do, on real devices and consoles. Each section names the task it checks.
Automated tests cover the code with fakes; these steps check the real services.

## P1-T9

Cloudinary and the profile photo (real upload).

1. Create a free Cloudinary account at cloudinary.com (if you don't have one). On the dashboard,
   note your **Cloud name**.
2. In the Cloudinary console open **Settings → Upload → Upload presets → Add upload preset** and set:
   - Signing mode: **Unsigned**
   - Preset name: `rooga_unsigned`
   - Folder: `rooga`
   - Allowed formats: `jpg, png, webp, heic`
   - Max file size: 5 MB
   - Incoming transformation: `c_limit,w_1080`

   Save.
3. In your `.env` (not `.env.example`) set:
   ```
   CLOUDINARY_CLOUD_NAME=<your cloud name>
   CLOUDINARY_UPLOAD_PRESET=rooga_unsigned
   ```
   `DATABASE_URL` and `FIREBASE_API_KEY` must also be set (live mode).
4. Stop the app completely and run it again (`flutter run`; on Windows with
   `GRADLE_USER_HOME=C:\g`). `.env` is read only at startup, so hot reload is not enough.
5. Sign in as a member (e.g. `youssef@5rooga.test`) and open the **Profile** tab. Under your name you
   should see **Add photo** (not "Profile photos aren't set up yet.").
6. Tap **Add photo → Take a photo**, allow camera access, take a picture and confirm.
   - You see "Uploading photo…" and then the SnackBar "Profile photo updated."
   - The round avatar now shows your photo, and the button says **Change photo**.
7. Tap **Change photo → Choose from gallery** and pick a different picture. The avatar changes.
8. Check the upload in Cloudinary: **Media Library → Folders → `rooga/profiles`** holds both images.
9. Check the database: Firebase Console → Realtime Database → `users/<your uid>/photoUrl` is a
   `https://res.cloudinary.com/...` address (the second photo).
10. Restart the app. After sign-in the Profile shows the same photo (it is read from `users/{uid}`).
11. Turn on airplane mode and try **Change photo** again. The SnackBar says
    "No internet connection." and the old photo stays. Turn airplane mode off.
12. (Optional) Put a wrong preset name in `.env`, restart, and try again: the SnackBar says
    "Couldn't upload the photo. Try again." Put the right name back and restart.
13. Check the photo button and note are readable (the app is dark only).

Notes:
- Uploaded images are never deleted from Cloudinary (deleting needs a signed request). Old
  profile photos stay in `rooga/profiles`.
- Friends still show letters, not photos (`users/{uid}` can only be read by its owner).

## P1-T10

Publish the security rules (this ends the console's test mode) and run the phase-1 check: a member
signs up and a manager signs in with the account the admin made, each adds a photo, both survive killing the app, both log out.

Before you start:
- P1-T9 is done: `.env` has `DATABASE_URL`, `FIREBASE_API_KEY`, `CLOUDINARY_CLOUD_NAME` and
  `CLOUDINARY_UPLOAD_PRESET`.
- Firebase console → **Build → Authentication → Sign-in method**: **Email/Password** is enabled.
- The venues are in the database (`seed/database.json` imported in phase 0). If you want to import
  the seed again, do it **before** step 1 of the member part: an import replaces the whole database,
  users included.
- Use a new email that has no account yet for the member, e.g. `sara@5rooga.test`. Make the
  manager's account as the admin first (README, "Venue manager accounts"): `nile@5rooga.test`,
  linked to Café Nile. Use any password of 6 or more characters that you use nowhere else.

**Publish the rules**

1. Run `flutter test` once. `test/rules_file_test.dart` must pass: it checks that
   `database.rules.json` is valid JSON and matches the app.
2. Firebase console → **Build → Realtime Database → Rules**. Select everything in the editor, delete
   it, paste the whole content of `database.rules.json`, and click **Publish**. (The same steps are in
   `README.md`, section "Rules".) There must be no error message. If there is one, stop and report it.
3. Check that test mode is over: in a browser (not signed in to anything special), open
   `<your DATABASE_URL>/venues.json`. The page must say `"error" : "Permission denied"`. If you see
   the venues instead, the rules were not published.
4. Stop the app completely and run it again (`flutter run`; on Windows with `GRADLE_USER_HOME=C:\g`).

**Member**

5. The app opens on the sign-in page. Tap **Create new account** at the end of the card. Enter the
   name `Sara`, the username `sara` (it says "Available"), the member email and the password twice,
   and tap **Create account**. You land on **Complete your profile** (#31): enter a mobile such as
   `01012345678` and tap the button to continue. You land on **Home**.
6. Firebase console → Realtime Database → Data:
   - `users/<Sara's uid>` has `name`, `email`, `role: "member"`, `username: "sara"` and `createdAt`.
   - `usernames/sara` is Sara's uid.
   (The uid is in **Authentication → Users**.)
7. Open **Explore**. The venues are listed (they are read with Sara's token).
8. Open **Profile → Add photo → Choose from gallery** and pick a picture. The SnackBar says
   "Profile photo updated." and the avatar shows the photo. `users/<uid>/photoUrl` is a
   `https://res.cloudinary.com/...` address.
9. Kill the app: open the recent-apps view and swipe 5rooga away. Open it again from the home screen.
   It opens straight on **Home**, not on sign in, and Profile still shows the photo.
10. **Profile → Sign out**. You are back on the sign-in page.
11. Sign in with Sara's email and a **wrong**
    password. "Wrong email or password." shows above the Sign in button. Sign in again with the
    right password: you land on Home.
12. Sign out again. Tap **Forgot password?**, check Sara's email is filled in and tap **Send link**.
    The SnackBar says "If … has an account, a reset link is on its way." and the email arrives
    (check spam). You don't have to use the link.

**Manager**

13. On the sign-in page sign in with the manager's email and password (there is no manager
    sign-up). You land on Café Nile's **Bookings**.
14. Try **Create new account** with a new email: the account is always a member (it lands on
    **Complete your profile**, then Home once a mobile is entered).
    Sign out again.
15. In the console, `users/<manager uid>` still has `role: "venueManager"` and
    `venueId: "cafe-nile"`, and `venueManagers/cafe-nile` is the manager's uid.
16. Open the **Venue** tab. Under **Your account** tap **Add photo → Choose from gallery** and pick a
    picture. The SnackBar says "Profile photo updated." and the circle shows the photo. In the
    console, `users/<manager uid>/photoUrl` is an `https://res.cloudinary.com/...` address.
17. Kill the app and open it again. It opens straight on the manager's **Bookings** (not on sign in), and the Venue tab still shows the photo.
    Then open the **Venue** tab → **Sign out**. You are back on the sign-in page.
18. Sign in as Sara (the member) once more. You land on the member **Home**, not on the manager
    screens. Sign out.

**Rules refuse what they should** (optional, 2 minutes)

19. Rules Playground: simulate a **set** of `/venueManagers/cafe-nile` as Sara's uid. The result
    must be **Denied** (only the admin links managers, in the console).
20. Firebase console → Realtime Database → **Rules → Rules Playground**: simulate a **read** of
    `/users/<Sara's uid>` with **Authenticated** on and a different UID (e.g. `someone-else`). The
    result must be **Denied**. (The full member/manager/stranger checks come in P6-T3.)

Report back: which step failed (if any) and the exact message you saw. "Permission denied" or
"Something went wrong" after step 2 most likely means a rule blocks a write the app makes.

Notes:
- Managers add their profile photo on the **Venue** tab (**Your account**), with the same button as
  a member's Profile. Dish photos for managers come in phase 2.
- If a sign-up's profile could not be saved (offline), the app asks for the name again on
  every start until it is saved ("Finish your profile"); **Sign out** there leaves it.
- After sign-up (and once for an older member without a mobile) **Complete your profile** asks
  for the mobile (e.g. 01012345678); you can't go on without it. As the venue manager, open that
  member's booking once it is accepted: **Guests** shows their name and mobile, and **Call** opens
  the phone's dialer. There is no **Guests** card while the request waits, and the mobile can't be
  read once the booking is settled or cancelled, or the member said no (Rules Playground: a read
  of `/users/<uid>/phone` as the manager is then **Denied**). Only members who joined count.
  Publish the new rules first (`venueGuests`, and the `phone` read rule).
- Test accounts stay in **Authentication → Users**. You can delete them there when you are done;
  then also delete their `users/<uid>` and `usernames/<username>` entries in the Data tab, or the
  usernames stay taken. Keep the managers: every venue needs one.

## P2-T1

Import the venue seed (with coordinates) into the real database.

1. In the project folder run `dart run tool/make_seed.dart`. It rewrites `seed/venues.json`,
   `seed/menus.json` and `seed/database.json`.
2. Firebase console → **Build → Realtime Database → Data**. Hover the **`venues`** node → **⋮ → Import
   JSON** → choose `seed/venues.json` → Import. This replaces only the `venues` node. If there is no
   `venues` node yet, first add one with **+** at the root (name `venues`, value `x`), then import
   onto it.
   The import doesn't touch `venueManagers`, so the managers stay linked.
3. Do the same on the **`menus`** node with `seed/menus.json`.
4. Never import `seed/database.json` at the root now that accounts exist: it would delete `users`,
   `usernames` and `venueManagers`.
5. Check: open `venues/cafe-nile` in the console; it shows `lat: 30.0609` and `lng: 31.2234`. Open
   the app signed in as a member, go to Explore: the six venues are listed as before.

## P2-T2

A manager's menu and settings changes are saved to the database (the full phase-2 check is P2-T8).

Before you start: P1-T10 and P2-T1 are done (rules published, venues and menus imported), and you
have a manager account that runs Café Nile and a member account.

1. Run the app (`flutter run`; on Windows with `GRADLE_USER_HOME=C:\g`) and sign in as the manager.
2. **Menu → Add dish**: name `Test fiteer`, price `150`, section Mains, no photo. Save. The dish shows
   at once and no SnackBar appears.
3. Firebase console → Realtime Database → `menus/cafe-nile`: a new 20-character id (starting with
   `-`) holds `name: "Test fiteer"`, `price: 15000`, `section: "mains"`, `available: true` and a
   `position` after the other dishes.
4. Turn **Test fiteer** off with its switch (sold out). In the console its `available` becomes
   `false`.
5. **Venue → Deposit per person**: set it to 300 and tap **Save**. In the console
   `venues/cafe-nile/deposit` is `30000`, and `lat`/`lng` are still there.
6. Sign in as the member on a second phone (or sign out and in again on the same phone). Plan a new
   outing at Café Nile and open its menu: **Test fiteer** is listed (sold out).
7. As the manager, turn on airplane mode and change the sold-out switch of any dish. A SnackBar says
   "Couldn't save the menu. Check your connection." Turn airplane mode off and change it again: it
   saves (check the console).
8. Clean up: tap **Test fiteer → Remove dish** (Undo is offered for a few seconds), and set the deposit
   back to 200 EGP. In the console the dish is gone from `menus/cafe-nile`.

Report back: the step that failed and the exact SnackBar text. "Couldn't save the menu" while
online most likely means the rules refuse the write (e.g. a price that isn't whole EGP).

## P2-T3

A dish photo picked by the manager is uploaded to Cloudinary when the dish is saved, and its
`https://` address is stored in the menu. If the upload fails, the dish is saved without its photo.

Before you start: P1-T9 is done (the unsigned preset `rooga_unsigned` exists and
`CLOUDINARY_CLOUD_NAME` / `CLOUDINARY_UPLOAD_PRESET` are in `.env`), P2-T2 passed, and you have a
manager account that runs Café Nile and a member account.

1. Run the app (`flutter run`; on Windows with `GRADLE_USER_HOME=C:\g`) and sign in as the manager.
2. **Menu → Add dish**: tap **Add a photo → Choose from gallery** (or **Take a photo**) and pick a
   picture. Name `Test koshary`, price `90`, section Mains. Tap **Save dish**. The dish shows at once
   with the photo, and no SnackBar appears.
3. Cloudinary console → Media Library → folder `rooga/dishes`: the new image is there.
4. Firebase console → Realtime Database → `menus/cafe-nile`: the new dish has
   `photoUrl: "https://res.cloudinary.com/<your cloud>/image/upload/.../rooga/dishes/...jpg"`.
   Nothing there starts with `/data/` or `file:` (a phone path never leaves the phone).
5. Sign in as the member (second phone, or sign out and in again). Plan an outing at Café Nile and
   open its menu: **Test koshary** shows the photo.
6. As the manager, open **Test koshary**, tap **Change photo**, pick another picture, turn on
   airplane mode, and tap **Save dish**. A SnackBar says "Saved without photo: couldn't upload it.
   Try adding it again." (followed by "Couldn't save the menu. Check your connection." because the
   database is offline too; the dish then keeps what the database last had, or the screen copy
   when the database can't be read either).
7. Turn airplane mode off. Open **Test koshary** again, pick a photo and save: it uploads (repeat
   step 4 to check the new `photoUrl`).
8. Optional, "not set up" note: remove the two `CLOUDINARY_*` lines from `.env`, restart the app and
   open **Menu → Add dish**. Instead of **Add a photo** it says "Dish photos aren't set up yet."
   Put the lines back afterwards.
9. Clean up: **Test koshary → Remove dish**. The dish leaves `menus/cafe-nile`. The images stay in
   Cloudinary (the app can't delete them: that needs a signed request); delete them in the Media
   Library if you like.

Report back: the step that failed and the exact SnackBar text. "Saved without photo" while online
most likely means the preset is wrong or not **Unsigned** (Cloudinary console → Settings → Upload).

## P2-T4

The venues list (with menus) from the last successful load is kept on the phone in a Hive box
(`cache`). After sign-in the app shows it at once, then loads from the database; offline it keeps
showing it. This is live mode only: the demo (no `DATABASE_URL`) has nothing to cache.

Before you start: P2-T1 is done (the venues are imported into the database), and you have a member
account. The phone has a working connection.

1. Run the app (`flutter run`; on Windows with `GRADLE_USER_HOME=C:\g`) and sign in as the member.
2. Open **Explore**: the imported venues show (Café Nile, Strike Alley Maadi, ...). This load is
   what gets saved on the phone.
3. Fully close the app (swipe it away from the recent apps), then turn on **airplane mode**.
4. Open the app again from its icon (not `flutter run`, which needs the connection for the
   debugger; or keep `flutter run` attached over USB and press `R` for a full restart). You are
   still signed in and land on Home.
5. Open **Explore**: the same venues show, even though the phone is offline (no spinner that never
   stops, no empty list). Start a **New outing**: the venue choices are the same places.
6. Turn airplane mode off. Fully close and reopen the app: the venues show at once and then
   refresh. To see the refresh, change a dish price in the Firebase console
   (`menus/cafe-nile/<dish>/price`, in piastres) before reopening; the new price shows after the
   load, and the next airplane-mode start (steps 3-5) shows the new price too.
7. Optional, first start ever offline: uninstall the app (or clear its storage in Android
   Settings → Apps → 5rooga → Storage → Clear storage), install it again, sign in, turn on
   airplane mode right after signing in and restart: Explore has no venues, because nothing was
   saved yet. That is expected.

Note: since P2-T5, Explore shows the "Offline. Showing places saved 12:40" note above the places
(see the P2-T5 checks). A venue manager's own pages show "Couldn't load your venue" with Retry when
their venue isn't cached.

Report back: the step that failed and what the screen showed (empty list, spinner that never stops,
or the sign-in page instead of Home).

## P2-T5

Explore now has pull to refresh, a price filter (Budget, Mid, Treat), and loading, empty and error
states. The filter and the states are covered by widget tests; these steps check the parts that need
a real phone and the real database. Before you start: P2-T4's checks pass, and you have a member
account.

1. Run the app (`flutter run`; on Windows with `GRADLE_USER_HOME=C:\g`), sign in as the member and
   open **Explore**. While the first load runs you may see a spinner with "Loading places…"; then
   the places show, each with its price word after the area (e.g. "Restaurant · Zamalek · Mid").
2. Tap **Budget**: only Sakia Rooftop is left ("1 place your group can book through 5rooga.").
   Tap **Treat** too: The Locked Room and Puzzle Box join it. Long-press a price chip: a tooltip
   says what it means (e.g. "Average dish, or deposit, under 100 EGP"). Tap both chips again to turn them off.
3. Type `nowhere` in the search bar: "No places match. Try another word or clear the filters." shows
   with a **Clear filters** button. Tap it: the search box empties and every place is back.
4. Pull to refresh: in the Firebase console change a dish price (`menus/cafe-nile/<dish>/price`, in
   piastres, e.g. make the cheapest dish 5000), then pull the Explore list down. The spinner shows
   at the top and Café Nile's "Menu from …" line shows the new price. Put the old price back.
5. Turn on **airplane mode** and pull to refresh again. The places stay, and a note above them says
   "Offline. Showing places saved HH:MM" (the time of the last successful load) with **Retry**.
6. Turn airplane mode off and tap **Retry** on that note: the note goes away and the places reload.
7. Optional, nothing saved yet: if you repeat P2-T4's optional step 7 (offline before anything was
   saved), Explore now shows "Couldn't load places. Check your connection." with **Retry** instead
   of an empty list. Turn airplane mode off and tap **Retry**: the places show.

Report back: the step that failed and what the screen showed (exact text of any message, or a
spinner that never stops).

## P2-T6

Explore now has a **Near me** chip (first in the price row). Tapping it asks for the phone's
location (only then, never at app start), lists the nearest places first and adds the distance to
each place, e.g. "Restaurant · Zamalek · Mid · 1.2 km". If location is off or denied, a SnackBar says
"Turn on location to sort by distance" and the order stays as it was. The sorting, the "x.x km" text
and the denied case are covered by tests; these steps check the real permission prompt, which only
a phone or emulator can show. Near me works in demo mode too (the fake places have coordinates), so
a database is not needed for these steps. Run on Windows with `GRADLE_USER_HOME=C:\g`.

The app was changed on Android (`ACCESS_COARSE_LOCATION` in `AndroidManifest.xml`) and iOS
(`NSLocationWhenInUseUsageDescription` in `Info.plist`), so do a full `flutter run` (not a hot
reload) after pulling these changes.

1. Emulator only: open Extended controls (⋯ on the emulator toolbar) → Location, search for
   "Zamalek, Cairo" (or set latitude 30.0609, longitude 31.2234), and press **Set location**. On a
   real phone, turn on Location in the quick settings.
2. Open the app (as a member, or in demo mode) and go to **Explore**. No location prompt shows yet.
3. Tap **Near me**. Android asks "Allow rooga to access this device's approximate location?". Pick
   **While using the app**. A small spinner may show in the chip for up to 8 seconds; then the chip
   is ticked, the nearest place is at the top, and every place's grey line ends with a distance
   such as "0.9 km". With the Zamalek point from step 1 the order is Café Nile (0.0 km), Zamalek
   Smash Padel, Sakia Rooftop, The Locked Room, Strike Alley Maadi, Puzzle Box.
4. Tap **Mid**: only the Mid places stay, still nearest first. Tap **Mid** again to turn it off.
5. Tap **Near me** again to turn it off: the usual order comes back and the distances stay.
6. Denied: Android Settings → Apps → rooga → Permissions → Location → **Don't allow**. Back in the
   app, turn Near me off if it is on and tap it again. Android may ask again (pick **Don't allow**)
   or not ask at all. The SnackBar "Turn on location to sort by distance" shows, the chip stays
   unticked and the order doesn't change. (The distances from step 3 may still show: the app keeps
   the last position it found until you sign out.)
7. Location off: give the permission back (**Allow only while using the app**), then turn Location
   off in the quick settings and tap **Near me**: the same SnackBar shows. Turn Location on again
   and tap **Near me**: the places sort by distance.
8. Optional, iPhone (needs a Mac): the prompt shows the text "Show the places nearest to you first
   on Explore." Pick **Allow While Using App** and repeat steps 3-5.

Report back: the step that failed and what the screen showed (no prompt, a spinner that never
stops, wrong order, or the exact text of any SnackBar).

## P2-T7

Venue details screen. Most of it is covered by widget tests; these steps check what only a real
phone shows: uploaded dish photos and the distance. A hot restart is enough (no new permissions).

1. Open the app as a member (or in demo mode) and go to **Explore**. Tap anywhere on **Café Nile**'s
   card except its button. The Café Nile page opens with "Restaurant · Zamalek · Mid", a "HOW
   BOOKING WORKS" card (orders ahead, deposit 200 EGP, menu price range, service and VAT) and the
   menu under Starters, Mains, Desserts and Drinks.
2. Live mode only: a dish whose photo was uploaded in P2-T3 shows that photo in its row (a coloured
   placeholder shows first while it loads). In airplane mode the placeholder stays and nothing
   breaks.
3. Go back, tap **Near me** (allow location as in P2-T6), then open Café Nile again: under the area
   line it says how far it is, e.g. "0.0 km away" with the emulator at Zamalek.
4. Tap **Plan an outing here** at the bottom: New outing opens with Café Nile already ticked.
5. Open **Strike Alley Maadi**: it says "This place has no menu in the app." and "Deposit 150 EGP per
   person to book".
6. Open a place again (the app is dark only): all text is readable and the cards stand out
   from the background.

Report back: the step that failed and what the screen showed.

## P2-T8

The phase-2 check: a manager's dish change reaches a member by pull to refresh, Explore still lists
the places in airplane mode, and the rules refuse a member who tries to write `venues` or `menus`.
No code changed for this task: `database.rules.json` already covers `venues` and `menus` (only the
venue's manager, listed in `venueManagers/{venueId}`, may write them; any signed-in user may read).

Before you start:
- P1-T10 and the P2-T1 to P2-T7 checks pass.
- You have a manager account that runs Café Nile (e.g. `nile@5rooga.test`) and a member account
  (e.g. `sara@5rooga.test`). Note both uids: Firebase console → **Authentication → Users**.
- Best with two devices (your phone and an Android emulator): the manager on one, the member on the
  other. With only one device, see the note after step 5.
- Run the app with `flutter run` (on Windows with `GRADLE_USER_HOME=C:\g`).

**Make sure the console has the current rules**

1. Run `flutter test`; it must pass (`test/rules_file_test.dart` checks `database.rules.json`).
2. Firebase console → **Build → Realtime Database → Rules**: select everything, delete it, paste the
   whole content of `database.rules.json` and click **Publish**. (Phase 2 added rules for `lat`,
   `lng` and `photoUrl`; publishing the same file again does no harm.) There must be no error.

**A manager's dish change reaches the member**

3. Member device: sign in as the member and open **Explore**. Tap **Café Nile**: **Mezze platter**
   costs 240 EGP. Go back to Explore and leave the app open there.
4. Manager device: sign in as the manager, open **Menu**, tap **Mezze platter**, change **Price** to
   `260` and tap **Save dish**. Then turn **Mixed grill**'s switch off (sold out). No SnackBar
   appears. In the console, `menus/cafe-nile/mezze/price` is `26000` and
   `menus/cafe-nile/grill/available` is `false`.
5. Member device: pull the Explore list down. When the spinner goes, tap **Café Nile**: Mezze platter
   now costs **260 EGP** and Mixed grill says **Sold out today**.
   One device only: after step 4 sign out and sign in as the member. The fresh sign-in load shows the
   change, but it does not test pull to refresh; P2-T5 step 4 covers that with a console edit.

**Airplane mode still lists the places**

6. Member device: fully close the app (swipe it away from the recent apps) and turn on
   **airplane mode**.
7. Open the app from its icon (or press `R` in an attached `flutter run`). You are still signed in.
   Open **Explore**: all the places are listed, with the note "Offline. Showing places saved HH:MM"
   and **Retry** above them. Tap **Café Nile**: Mezze platter still shows **260 EGP** (the copy saved
   on the phone in step 5).
8. Turn airplane mode off and tap **Retry**: the note goes away.

**Put the menu back**

9. Manager device: set Mezze platter's price back to `240` and turn Mixed grill on again. Member
    device: pull Explore down; Café Nile shows 240 EGP and Mixed grill without "Sold out today".

**The rules refuse a member's write** (Rules Playground; nothing is really written)

10. Firebase console → **Realtime Database → Rules** → **Rules Playground** (button next to the
    editor).
11. Member writes a venue: **Simulation type** `set`, **Location** `/venues/cafe-nile/deposit`,
    **Data** `0`, **Authenticated** on (any provider), **UID** = the member's uid. Click **Run**. The
    result must be **Simulated set denied**.
12. Member writes a menu: **Simulation type** `set`, **Location** `/menus/cafe-nile/free-food`,
    **Data** `{"name": "Free food", "price": 100, "section": "mains"}`, same member UID. **Run**:
    **Simulated set denied**.
13. Control (shows the path in step 11 was right): repeat step 11 with **Data** `20000` and the
    **manager's** uid. The result must be **Simulated set allowed**. (Simulated only: the database
    does not change.)
14. Reads: simulation type `read`, location `/venues`, Authenticated on with the member's uid →
    **allowed**. The same with **Authenticated** off → **denied**.

Phase 2 is done when steps 5, 7, 11 and 12 pass.

Report back: the step that failed and what you saw (the exact SnackBar or note text, the price the
member saw, or the Playground's result line). If step 11 or 12 says **allowed**, copy the rule line
the Playground highlights: the console may still have old rules (repeat step 2).

## P3-T9

(Superseded by change #20: nobody pays before the venue accepts, so the order is now Order →
Waiting for the venue → Deposits → Booked, and members can no longer move `deposits` →
`pendingVenue`. Steps 5-8 below fail with the current rules; use "Change #14" for the flow.)

Publish the phase-3 rules and run the two-device check: a deposit paid on one phone shows on the
other without refreshing, the manager's Accept reaches the organizer at once, a stranger can't read
the outing, and the manager's bookings query is allowed.

What changed in `database.rules.json` (phase 3 only; P4-T11 removes both again, when deposits are
paid online through the backend):
- `outings/$oid/depositsPaid/$uid` now has a `.write`: a member may mark **their own** deposit as
  paid, only while the outing's status is `deposits`.
- `outings/$oid/status` has one more allowed move: a member may move `deposits` → `pendingVenue`. (The phone that pays the last deposit
  writes this.)

The `.indexOn: ["venueId"]` for the manager's bookings query was already in the file and is
published with it.

Before you start:
- The P1-T10, P2 and P3-T8 checks pass. You have two member accounts that are friends (one sent a
  friend request by username and the other accepted it), e.g. `youssef@5rooga.test` and `sara@5rooga.test`, and the manager of Café
  Nile (e.g. `nile@5rooga.test`). In the seeded data Café Nile needs a pre-order and takes a 200 EGP
  deposit, so an outing there goes Order → Deposits → Waiting for the venue → Booked.
- Note the three uids: Firebase console → **Authentication → Users**.
- Two devices: your phone (Youssef, the organizer, the whole time) and an Android emulator (Sara
  first, then the manager). Run the app on both with `flutter run` (on Windows with
  `GRADLE_USER_HOME=C:\g`). Use a fresh `flutter run` of the current code, not an old install.

**Publish the rules**

1. Run `flutter test`; it must pass. `test/rules_file_test.dart` now also checks that every outing
   write the app makes has its own rule and that the two phase-3 clauses are there.
2. Firebase console → **Build → Realtime Database → Rules**: select everything, delete it, paste the
   whole content of `database.rules.json` and click **Publish**. There must be no error. If there is
   one, stop and report the message.

**Create the outing and order (both devices)**

3. Phone (Youssef): **Home → New outing**. Name `Rules check`, pick any day and time, under
   **Where?** pick only **Café Nile**, under **Who's coming?** tap **Sara**, then **Create outing**.
4. Emulator (Sara): stay on **Home** and don't pull or restart. Within a few seconds the invite
   `Rules check` appears. Open it and tap **Join outing**.
5. Both devices: tap **Order from the menu**, add one dish and tap **Confirm my order**. When the
   second order is confirmed, both phones move to the **Deposits** step by themselves (the card says
   `0 of 2 paid`).

**A deposit shows on the other device without refreshing**

6. Keep the outing open on both devices. Phone (Youssef): tap **Pay my deposit**, then
   **Pay 200 EGP**. The SnackBar says `Deposit paid: 200 EGP.`
7. Emulator (Sara), without touching anything: within a few seconds the Deposits card says
   `1 of 2 paid` and Youssef's row says **Paid**. (Check in the console:
   `outings/<id>/depositsPaid/<Youssef's uid>` is `true`.)
8. Emulator (Sara): tap **Pay my deposit → Pay 200 EGP**. Sara's phone writes the last deposit and
   moves the outing on. Both devices now show **Waiting for Café Nile** (status `pendingVenue` in the
   console). No `Couldn't save your deposit.` SnackBar may appear; if one does, the console still
   has the old rules (repeat step 2).

**The manager's bookings query and Accept**

9. Emulator: **Profile → Sign out**, sign in as the Café Nile manager. The **Bookings** tab lists
   `Rules check` with a **Waiting** chip. (This proves the `orderBy="venueId"` query rule works.)
   If Bookings says `No bookings yet.` instead, look in the `flutter run` console of the emulator
   for a line starting with `Bookings stream stopped:` and report it: the plan then switches to the
   `venueManagerId` fallback (architecture §1). Do not change the rules in the console.
10. Phone (Youssef): keep the `Rules check` outing open on screen.
11. Emulator (manager): open `Rules check`, tap **Accept**, type `table 7` in **Table (optional)**
    and tap **Accept booking**. The SnackBar says `Booking accepted.`
12. Phone (Youssef), without touching anything: within a few seconds the card changes to
    **You are booked at Café Nile** with **Your table: table 7**. In the console the status is
    `confirmed` and `tableLabel` is `table 7`.

**Rules Playground** (simulated only; nothing is written). Firebase console → **Realtime Database →
Rules → Rules Playground**. Use `/outings/<id>` with the outing's id from the console.

13. Stranger can't read: **Simulation type** `read`, **Location** `/outings/<id>`, **Authenticated**
    on, **UID** `stranger-uid` (any uid that isn't in the outing). **Run** → **Simulated read
    denied**.
14. Controls for step 13: the same read with Sara's uid → **allowed**; with the Café Nile manager's
    uid → **allowed**; with **Authenticated** off → **denied**.
15. A member can't pay someone else's deposit: **Simulation type** `set`, **Location**
    `/outings/<id>/depositsPaid/<Youssef's uid>`, **Data** `true`, Authenticated with **Sara's**
    uid → **denied**.
16. Deposits are closed outside the Deposits step: the same as step 15 but with **Youssef's** uid
    (his own deposit). The outing is now `confirmed`, so → **denied**.
17. A member can't book the table themselves: **Simulation type** `set`, **Location**
    `/outings/<id>/status`, **Data** `"pendingVenue"`, Sara's uid → **denied** (the status is
    `confirmed`, not `deposits`).

**Clean up**

19. Phone (Youssef): open each test outing, tap the pencil button (**Edit outing**) →
    **Cancel outing** → **Cancel outing**. It
    leaves Home on both devices. (A confirmed outing can still be cancelled in phase 3.)

Phase 3 is done when steps 7, 8, 9, 12, 13, 15 and 16 pass.

Report back: the step that failed and what you saw (the SnackBar text, what the other device showed
and after how long, the Playground's result line, or the `Bookings stream stopped:` line). If a
Playground step says **allowed** where it should say **denied**, copy the rule line the Playground
highlights.

## P4-T4

The manager's live orders board: in the booking, the **Kitchen order** card now has one row per
order line ("1 × Mixed grill", who it is for) with a **Served** switch. Flipping it writes
`outings/<id>/served/<lineKey>` (`true`, or deleted when switched back). The rule for `served` is
already in `database.rules.json` (only the venue's manager may write it); if you published the
rules in P3-T9 or later, there is nothing new to publish.

Before you start:
- The P3-T9 check passes. You have a member phone (e.g. Youssef, the organizer) and a second device
  signed in as Café Nile's manager (e.g. `nile@5rooga.test`). Run with a `DATABASE_URL` in `.env`.

Steps:
1. Phone (Youssef): plan an outing at **Café Nile** with Sara, order a few dishes (one of them a
   shared dish), pay the deposits, and let the manager accept, as in P3-T9. The outing is **Booked**.
2. Manager device: **Bookings** → open the outing. The **Kitchen order** card shows one row per
   dish per person, shared dishes as "Shared · added by …", every switch off, and
   "N of N left to serve" above them.
3. Manager device: switch **Served** on for one row. The line above changes to "N−1 of N left to
   serve" at once. Firebase console → Realtime Database → `outings/<id>/served` now has that line
   key (e.g. `<uid>~grill`) set to `true`.
4. Phone (Youssef): order one more dish with **Add to the bill** and confirm. Within a few seconds,
   without refreshing, the manager's board shows the new row (switch off) and the count grows by
   one.
5. Manager device: switch the row from step 3 off again. The key disappears from
   `outings/<id>/served` in the console, and the count goes back up.
6. Rules Playground (console → Realtime Database → Rules → Rules Playground): **Simulation type**
   `set`, **Location** `/outings/<id>/served/<uid>~grill`, **Data** `true`, **Authenticated** with
   Youssef's uid → **denied** (members can't mark food served). The same with the manager's uid →
   **allowed**.
7. Optional, manager device: turn on airplane mode and flip a switch. After a few seconds a
   SnackBar says "Couldn't save what was served. Check your connection." Turn airplane mode off
   and reopen the booking: the switch shows what the database has.

P4-T4 is done when steps 3, 4, 5 and 6 pass.

Report back: the step that failed and what you saw (the count text, the console value, the
Playground result line, or the SnackBar text).

## P4-T7

(Replaced by change #19: card payments now go through Paymob in test mode; see "Change #19" at
the end. The simulated `/api/payments/online` answers 410.) Online payments in the app (share and
deposit) through the backend. Online payment was **simulated**: no money moved.

Before you start:
- The backend (P4-T6) is deployed on Vercel with `FIREBASE_SERVICE_ACCOUNT` and `DATABASE_URL`
  set in its environment variables, and `GET <BACKEND_URL>/api/health` answers.
- `.env` in the app has `BACKEND_URL=https://<your-project>.vercel.app` (no trailing slash needed),
  next to `DATABASE_URL` and `FIREBASE_API_KEY`. Restart the app after changing `.env`.
- Two member phones: Youssef (organizer) and Sara, with at least 200 points on Youssef's account
  (console → Realtime Database → `loyalty/<Youssef's uid>/points`; set it to `240` by hand for
  this test).

Steps:
1. Without `BACKEND_URL` first: remove the line from `.env`, restart, open a closed bill as Sara.
   The payment panel says "Paying cash at the venue. Online payments aren't set up yet." and the
   **Online** choice can't be picked. Cash still works. Put `BACKEND_URL` back and restart.
2. Youssef: plan an outing at a venue with a deposit, invite Sara, order. At the deposits step tap
   **Pay my deposit** → the sheet shows "Demo payment: no real money moves" → pay. The button
   shows "Paying…" for a moment (longer on a cold start), then "Deposit paid: … EGP.".
3. Console: `outings/<id>/depositsPaid/<Youssef's uid>` is `true`, `pointsHistory/<uid>/<id>_deposit`
   exists;
   `loyalty/<uid>/points` went up by the deposit's points (1 per 10 EGP).
4. Sara pays her deposit the same way. The outing moves on by itself (to the venue's answer).
5. After the outing is booked and something is ordered, Youssef closes the bill (P4-T1).
6. Youssef: on the bill, the panel says "Paying online · using 200 points". Tap **Pay … · earn …
   points** and confirm. The button shows "Paying…", then the SnackBar "Paid … EGP. You earned …
   points." The Home points card shows the new balance (it comes from the backend's answer).
7. Console: `outings/<id>/paymentStatuses/<uid>` is `paidOnline`; `pointsHistory/<uid>` has two
   new entries (`<id>_share` with the points earned, `<id>_share_discount` with −200).
8. Optional: turn on airplane mode on Sara's phone and pay online. After up to 15 seconds a
   SnackBar says "The payment didn't go through. Check your connection and try again." Turn
   airplane mode off and pay again: it goes through once (`paymentStatuses/<uid>` is `paidOnline`,
   points changed once; paying again is refused).

P4-T7 is done when steps 2, 3, 6 and 7 pass.

Report back: the step that failed and what you saw (the SnackBar text, the button label, or the
console values).

## P4-T10

AI split rules ("Describe it" in the "Who pays 0?" sheet). Needs the backend (P4-T7 set-up) and a
Gemini key.

1. Get a free Gemini API key at Google AI Studio (aistudio.google.com, "Get API key").
2. Vercel → your backend project → Settings → Environment Variables: add `GEMINI_API_KEY` with that
   key (Production). Redeploy. Opening `<BACKEND_URL>/api/health` should show `gemini: true`.
3. Make sure `.env` on your laptop has `BACKEND_URL`, then `flutter run` on your phone and sign in
   as Youssef.
4. Use an outing Youssef organizes with Sara and Omar going, booked and with something ordered
   (bill not closed yet). Open the bill and tap **Review** on the exceptions card.
5. Under "Describe it", type `It's Omar's birthday, he doesn't pay. Sara covers Mariam.` and tap
   **Suggest**. The button shows "Reading…", then a preview: a note such as "Omar pays 0
   (Birthday).", a chip "Omar · Birthday" and a line starting with "Not applied:" about Sara.
6. Tap **Apply**. The SnackBar says "The bill is split again." The exceptions card is titled
   "EXCEPTIONS (AI)" and shows the note; Omar's share is 0.
7. Console: `outings/<id>/exceptionReasons` is `{ <Omar's uid>: "Birthday" }` and
   `outings/<id>/exceptionsNote` has the note.
8. Type `Nobody pays, it's all free` and tap **Suggest**: the preview must not mark everyone (at
   least one person still pays; the rest shows under "Not applied").
9. Optional: turn on airplane mode and tap **Suggest**: after up to 20 seconds the sheet says
   "No connection to the server. Check your internet." and the switches below still work.
10. Optional, before step 2 (no key yet): **Suggest** shows "The server isn't set up for AI yet."
    Other causes have their own message: no `BACKEND_URL` in `.env` ("AI isn't set up in this
    app..."), signed out ("You're signed out..."), timeout ("The AI took too long..."), or
    "Server error: ..." (e.g. a wrong Gemini key or model; Vercel logs show Google's status). The
    app's debug log prints `Backend /api/ai/...: <status code>` for every request.

P4-T10 is done when steps 5, 6, 7 and 8 pass.

Report back: the step that failed and what you saw (the preview text, the SnackBar, or the console
values).

## P4-T11

Phase-4 rules and the full check (the plan's "done when"). Do this only after the P4-T7 set-up
works (backend deployed, `FIREBASE_SERVICE_ACCOUNT`, `DATABASE_URL` and `BACKEND_URL` set):
from now on only the backend may mark deposits as paid, so without it no deposit can be paid: the deposits step then says so.

What changed in `database.rules.json`: the two phase-3 clauses are gone. A member can no longer
write `depositsPaid`, and an ordinary member can no longer move an outing out of `deposits`. The
organizer's "Confirm booking" still can. In the app, declining an invite no longer moves the deposit
step on (the organizer gets the "Confirm the booking" to-do instead).

1. Run `flutter test`; it must pass (`test/rules_file_test.dart` checks the new rules).
2. Firebase Console → Realtime Database → **Rules**: delete everything, paste the whole content of
   `database.rules.json` and click **Publish**. There must be no error.
3. Make sure `.env` on your laptop has `BACKEND_URL`, then `flutter run` on two phones (or a phone
   and an emulator) signed in as Youssef and Sara. Make two more accounts, Omar and Ali, and add
   them as friends.
4. As Youssef, plan an outing at a venue with a deposit, invite Sara, Omar and Ali; everyone
   joins, orders and pays their deposit online (each phone: **Pay deposit**). After the last
   deposit the outing moves on by itself (to the venue's answer, or booked when the venue has no
   manager). If the venue has a manager, accept the booking on the manager's phone.
5. Make sure the order has a **shared dish** (e.g. Sara adds a shared Fries).
6. As Youssef open the bill → **Review** exceptions → mark **Omar · Birthday** → Save. Omar's
   share is 0 and his part is split among the other three.
7. Check the split by hand: each person = own items + equal part of the shared dish + their part of
   service (12%) and VAT (14%) − their deposit; Omar pays 0; the shares add up exactly to "Left to
   pay". Then tap **Close the bill**.
8. **Online:** Youssef pays his share online. He sees "Paid online", and on Rewards his points go
   up by 1 per full 10 EGP paid.
9. **Cash:** Sara chooses cash ("Cash pending"). On the manager's phone open the booking → Payments → confirm Sara's cash. Ali pays too.
10. After the last payment the outing shows **Settled** on every phone, and in the console
    `outings/<id>/status` is `settled`.
11. **Denied writes:** Console → Realtime Database → Rules → **Rules Playground**. Choose
    *Authenticated*, provider *Password*, and paste Sara's uid as the UID.
    - Simulation type **Set**, location `/outings/<id>/depositsPaid/<Sara's uid>`, data `true`
      → **Run**: it must say **Denied**.
    - Location `/loyalty/<Sara's uid>/points`, data `9999` → **Run**: **Denied**.
    - Location `/outings/<id>/status` on an outing in `deposits` with data `"confirmed"` as Sara
      (not the organizer) → **Denied**.

P4-T11 is done when steps 4, 7, 8, 9, 10 and 11 pass.

Report back: the step that failed and what you saw (the shares on each phone, the points, the
status in the console, or the Playground's answer).

## P5-T5

Push notifications (Firebase Cloud Messaging) on a real Android phone. Push on iPhone needs a paid
Apple account, so test on Android only. Until you do step 3 the app runs with push off
(`lib/firebase_options.dart` is a placeholder), and everything else works.

Before you start:
- Live mode: `.env` has `DATABASE_URL` and `FIREBASE_API_KEY`.
- The backend is deployed and `BACKEND_URL` is in `.env`, and Vercel has the
  `FIREBASE_SERVICE_ACCOUNT` env var (the backend sends the pushes with it).
- Two Android phones (or one phone and an emulator with Google Play), signed in as two members,
  e.g. Youssef and Sara.

1. Install the tools once (in a terminal):
   ```
   npm install -g firebase-tools
   firebase login
   dart pub global activate flutterfire_cli
   ```
2. In `C:\flutter_uni\khrooga` run:
   ```
   flutterfire configure
   ```
   Pick your Firebase project and the **android** platform (iOS is optional). It replaces
   `lib/firebase_options.dart`, adds `android/app/google-services.json` and adds the
   google-services Gradle plugin lines. Don't edit these by hand.
3. Run `flutter analyze` (no issues) and commit those files: they are public client settings and a
   fresh clone needs them to build.
4. Stop the app completely and run it again on the phone (`flutter run`; on Windows with
   `GRADLE_USER_HOME=C:\g`). In the debug console you must **not** see
   "Push notifications are off".
5. Sign in as Youssef. On Android 13+ the phone asks "Allow 5rooga to send you notifications?" →
   **Allow**.
6. Firebase console → Realtime Database → `users/<Youssef's uid>/fcmTokens` has one long key with
   the value `true`.
7. **App open:** keep Youssef's app on Home. On Sara's phone create an outing and invite Youssef.
   Youssef sees a SnackBar with the title and an **Open** button. Tap **Open**: the outing opens.
   The bell on Home gets a badge, and tapping it shows the invite on the Notifications screen.
8. **App in the background:** press Home on Youssef's phone. Sara does another step (e.g. closes the
   vote). A notification appears in the phone's notification tray. Tap it: the app comes back on
   that outing.
9. **App closed:** swipe 5rooga away from recent apps on Youssef's phone. Sara does another step.
   Tap the notification: the app starts and opens that outing (after the splash screen).
10. **Manager:** sign a venue manager in on one phone; when a member requests a booking at their
    venue, the manager gets "booking requested" and tapping it opens the booking.
11. **Sign-out:** on Youssef's phone, Profile → Log out. In the console the token under
    `users/<Youssef's uid>/fcmTokens` is gone, and Sara's next step sends nothing to that phone.
12. (Optional) If no notification arrives at all: Firebase console → Messaging → **Send test
    message**, paste the token from step 6. If that arrives, the app side works and the problem is
    the backend (check Vercel's logs for `/api/notify`).

P5-T5 is done when steps 6 to 9 and 11 pass.

### Push not arriving (#21)

Test push on the **real phone** only: the emulator's Google Play services can't receive pushes (they
crash with "NetworkCapability 37 out of range").

1. Run the app on the phone (`flutter run`, live mode, Firebase set up). Sign in.
2. Android 13+: allow the "send you notifications" dialog. If you said no before: Android Settings →
   Apps → 5rooga → Notifications → on. The debug console shows `Push permission: authorized`.
3. The debug console shows `Push token saved at users/<uid>/fcmTokens`; the Firebase console →
   Realtime Database has that token under `users/<uid>/fcmTokens`.
4. The app has no test button any more (#32). Trigger a real event from **another account** (a
   second phone, or a friend) that targets this phone's user, e.g. a friend request: the sender
   never gets their own notification. With the app open a SnackBar shows it; with the app in the
   background the phone's notification tray shows it, and tapping it opens the right screen.
5. If nothing arrives: do steps 2 and 3 again (close and open the app so it saves a new token) and
   check Vercel's logs for `/api/notify` (the FCM error code is logged). `POST /api/notify/test`
   still exists on the backend for debugging (see backend/README.md).

### Mark all as read (#32)

1. Open the bell (Notifications) with unread updates: each unread one says "New"; the badge stays.
2. Tap **Mark all as read** in the app bar: every "New" goes, the button greys out, and back on Home
   the bell has no badge. Close and open the app: still no badge.

Done when steps 4 and 5 pass.

Report back: the step that failed and what you saw (the debug console line, the console's
`fcmTokens`, or Vercel's log).

## P5-T7

AI venue suggestions ("Suggest places" on New outing). Needs the backend (P4-T7 set-up), the Gemini
key (P4-T10 steps 1-2) and the seed venues in the database.

1. Open `<BACKEND_URL>/api/health`: it must show `gemini: true`. If not, do P4-T10 steps 1 and 2.
2. `flutter run` on your phone (on Windows with `GRADLE_USER_HOME=C:\g`) and sign in as Youssef.
3. Home → new outing. Tap two friends first (so the group size is 3), then tap **Suggest places**.
4. Type `Something active and cheap near Zamalek` and tap **Suggest**. The button shows
   "Thinking…", then 1 to 3 of our venues appear, ticked, each with a short reason (for example
   Zamalek Smash Padel, "Active, 100 EGP deposit, in Zamalek"). Every name must be one of the venues
   in the list under "Where?" (no invented places).
5. Untick one and tap **Add to places**. The sheet closes and only the ticked venues are ticked under
   "Where?". With two or more, the subtitle says "… places picked · your friends will vote".
6. Tap **Suggest places** again, type `A quiet dinner with good food` and tap **Suggest**: the
   answer changes (e.g. a restaurant or café first).
7. Tap **Pick places yourself**: the sheet closes and nothing changes.
8. Optional: turn on airplane mode, tap **Suggest places** → **Suggest**. After up to 20 seconds the
   sheet says "No connection to the server. Check your internet." and **Pick places yourself** closes it; the venue
   list still works.
9. Optional, before the Gemini key is set: **Suggest** shows "The server isn't set up for AI yet."

P5-T7 is done when steps 4, 5 and 7 pass.

Report back: the step that failed and what you saw (the sheet's text, or Vercel's log for
`/api/ai/venue-suggestions`).

## P5-T8

The phase-5 "done when" check: with the app closed, the organizer's phone gets "Booking accepted",
tapping it opens that outing, and the bell's badge on Home counts it. Do P5-T5 first (push must work).

Before you start:
- Live mode, backend deployed with `FIREBASE_SERVICE_ACCOUNT` set (as in P5-T5).
- Phone A (Android) signed in as Youssef, the organizer. Phone B (or an emulator) signed in as the
  manager who runs Café Nile (`nile@5rooga.test` from P1-T9).

1. On phone A (Youssef) create an outing at **Café Nile** with Sara, and take it to the booking step
   until the outing says "Waiting for Café Nile". Phone B gets "New booking request" (P5-T5 step 10).
2. On phone A tap the bell on Home once, so every older update is seen and the bell has no badge.
3. Close the app on phone A completely: swipe 5rooga away from recent apps.
4. On phone B, Bookings → open the outing → **Accept** → **Accept booking**.
5. Within a few seconds phone A shows a notification **Booking accepted** with the text
   "Café Nile accepted <outing name>."
6. Tap it. The app starts and, after the splash screen, opens **that outing** (not Home), which now
   shows the booking as accepted.
7. Go back to Home. The bell shows a badge of 1 (the new update).
8. Tap the bell: the Notifications screen has "Booking accepted" at the top. Go back: the badge is
   gone (the update is now seen).
9. Firebase console → Realtime Database → `notifications/<Youssef's uid>` has the new entry with
   `event: "bookingAccepted"` and the outing's id.

P5-T8 (and phase 5) is done when steps 5, 6 and 7 pass.

Report back: the step that failed and what you saw (the notification text, the page that opened,
the badge number, or Vercel's log for `/api/notify`).

## P6-T1

States sweep: the loading, empty and error screens, checked on your phone (the app is dark only).

1. Run the app with your `.env` (live mode) and sign in as a member. Right after sign-in, Home's
   **Upcoming** section and the Outings tab show a spinner for a moment, then your outings (or "No
   outings yet" / "No upcoming outings" when you have none). They must never show "No outings yet" first and
   then jump to your outings.
2. Turn on airplane mode, close the app fully and open it again. After about 15 seconds Home and
   the Outings tab say "Couldn't load your outings. Check your connection." with **Retry**.
3. Turn airplane mode off and tap **Retry**: the outings load.
4. Sign in as a venue manager with no bookings: Bookings shows "No bookings yet." Repeat step 2 on
   the manager's phone: Bookings shows the same error with **Retry**.
5. Open Home, Outing details and Bill and compare them with the
   `design/` screenshots (`B · Home · dark.png`, `B · Outing details · dark.png`,
   `B · Bill and payment · dark.png`): same colours, no white boxes, all text readable. Do the same
   for the spinner and error screens from steps 1–4.

P6-T1 is done when steps 1–5 pass. Report back the step that failed and a screenshot.

## P6-T2

Tablet layout: the side rail on wide screens, checked by rotating a real phone (and a tablet or
tablet emulator if you have one). Demo mode is enough; live mode works the same.

1. Turn on auto-rotate on your phone and run the app (`flutter run`). Sign in as a member. In
   portrait the four tabs are in the bottom bar.
2. Rotate the phone to landscape. The bottom bar goes away and the same four tabs (Home, Explore,
   Outings, Profile) appear in a rail on the left, with their labels. Nothing shows the yellow and
   black overflow stripes.
3. Still in landscape, tap each tab in the rail and scroll each screen to the bottom. On Outings,
   the search bar and the Upcoming / Past buttons fit the width.
4. Open the Profile tab, rotate back to portrait: Profile is still the open tab and the bottom bar
   is back.
5. Repeat steps 2–4 signed in as a venue manager (Bookings, Menu, Venue).
6. Optional: on a tablet or a tablet emulator (e.g. Pixel Tablet in Android Studio), the rail shows
   in both portrait and landscape.

P6-T2 is done when steps 1–5 pass. Report back the step that failed and a screenshot.

## P6-T6

Final verification and rehearsal. The local checks already pass (on 2026-11-13: `dart format .`
changed nothing, `flutter analyze` found no issues, `flutter test` passed all 777 tests, and
`npm test` in `backend/` passed all 77). These steps are the parts only you can do.

1. **Re-run the checks after your last change.** In the project folder run `dart format .`,
   `flutter analyze` (must say "No issues found!") and `flutter test` (must say "All tests
   passed!"). Then in `backend/` run `npm test` (must say `fail 0`).
2. **Commit and push** everything you want graded to GitHub (merge your phase branches into `main`
   the way you usually do). Check on github.com that `.env` is **not** in the repo.
3. **Deploy the backend.** Follow `backend/README.md` → "Deploy (once)" (or push, if the Vercel
   project deploys from GitHub). In Vercel → Settings → Environment Variables check that
   `GEMINI_API_KEY`, `FIREBASE_SERVICE_ACCOUNT` and `DATABASE_URL` are set for Production, and
   redeploy after changing any of them.
4. **Deploy the rules.** Paste `database.rules.json` into Firebase console → Realtime Database →
   Rules → Publish, so the console matches the repo.
5. **Health check.** Open `<BACKEND_URL>/api/health` in a browser. It must show `firebase: true`
   and `gemini: true`.
6. **Fresh clone builds by following the README.** In a new folder (e.g. `C:\fresh`) run
   `git clone https://github.com/Omarsherif2815/5rooga-app.git` and follow only `README.md`:
   - "Quick start: demo mode": copy `.env.example` to `.env` and leave every value empty (the file
     must exist, `pubspec.yaml` lists it as an asset). `flutter pub get` and `flutter run` start
     the app with fake data. Tap **Try the demo as Youssef** and open Home, an outing and its bill.
   - "Live setup (once)": copy `.env.example` to `.env`, fill in your values, run again and sign in
     with a real test account.
   - Also run `flutter test` in the clone (must pass). On Windows use `GRADLE_USER_HOME=C:\g`.
   Write down every step where the README was unclear or missing something and fix the README.
   Delete the clone afterwards.
7. **Rehearsal 1.** With the devices from `docs/demo-script.md` → "Cast and devices", do "Before
   the presentation" and then run "The demo" from create to settled, with a timer. Note where you
   stalled.
8. **Fix and reset.** Fix anything that broke in step 7 (and repeat step 1 if you changed code).
   Cancel the rehearsal outing (Edit outing → Cancel outing) so Home is clean.
9. **Rehearsal 2.** Run the whole demo again end to end. It must pass with no fixes in between.
   Try one fallback from "If something goes wrong" too (e.g. set `useLiveStream = false` in
   `lib/services/live_value.dart`, rebuild, check that the outing still updates, then set it back
   to `true`).
10. **Backup video.** Record the screen of a full successful run (phone screen recording plus the
    emulator, or one screen recorder on the laptop with the phone mirrored). Check the video plays
    and the numbers are readable. Keep it on the laptop and on a USB stick or cloud drive.

P6-T6 is done when steps 1–10 pass: checks green, backend and rules deployed, a fresh clone builds
from the README alone, two rehearsals ran end to end, and the backup video is saved. Report back the
step that failed and what you saw.

## Change #13: working hours

1. Publish `database.rules.json` again (it now checks `venues/{id}/hours`). To give the live venues
   hours without re-importing, the manager can set them in the app (step 2).
2. Signed in as the Café Nile manager: Venue → Working hours → set Friday to 12:00 PM – 1:00 AM and
   close Saturday. The Data tab shows `venues/cafe-nile/hours/fri = {open: "12:00", close: "01:00"}`
   and no `sat`.
3. As a member: Explore → Café Nile shows the hours and "Open now" or "Closed".
4. New outing → pick a Saturday → Café Nile says "Closed then" and Create says "Café Nile is closed
   then".
5. Backend (after Vercel redeployed): plan an outing at Café Nile on a Friday at 8:00 PM, then as the
   manager change Friday to 9:00 PM – 1:00 AM before the booking request is sent. When the last
   order is in (the booking request goes to the venue, before anyone pays), the outing turns "Not
   accepted" with the reason "Outside working hours" and the people going get "Booking not
   accepted".

## Change #10: Notifications, Needs you and the Outings tab

Demo mode is enough for steps 1–3; step 4 needs live mode with push (P5-T5).

1. Home: "NEEDS YOU" is at the top (deposit, vote...), invites keep their own ticket below.
2. Tap the bell: the Notifications screen opens ("No notifications" in the demo). Back.
3. Outings tab: Upcoming lists your outings; type "padel" in the search: only Padel doubles stays.
   Tap **Past**: settled outings show "You paid ... EGP", cancelled ones show "Cancelled".
4. Live: have someone accept a booking. The bell gets a badge; the push still opens the outing;
   the Notifications screen lists it, and opening it clears the badge.

Report back: the step that failed and a screenshot.

## Change #24: notifications for venue managers

Step 1 works in the demo; steps 2–4 need live mode with push and the backend redeployed.

1. Demo as Café Nile: Bookings, Menu and Venue each have a bell top right. Tap it: the
   Notifications screen opens ("No notifications"). Back.
2. Live, signed in as the manager on one phone and a member on another: the member's group sends a
   booking request. The manager gets a push "New booking request"; the bell gets a badge; tapping the
   update opens the booking.
3. An invitee declines the invite after the request: the manager gets "Someone can't come".
   The organizer cancels another requested outing: the manager and the friends get "Outing cancelled".
4. Close the bill, pay one share cash: the manager gets "The bill is ready" (text: the bill is
   closed) and "Payment to confirm". Confirm every payment: "Bill settled" reaches the organizer.

Report back: the step that failed and a screenshot.

## Change #3: usernames and friend requests

Needs the new rules and the backend's `api/friends/*` (publish `database.rules.json`, push the
backend so Vercel deploys it) and `BACKEND_URL` in `.env`.

1. Create a new member account: the **Username** field says "Available" for a free name and
   "That username is taken." for one someone has (e.g. `sara`).
2. Sign in with an account made before usernames: the app asks "Pick a username" once, then
   opens Home. `users/<uid>/username` and `usernames/<name>` are written.
3. Youssef: **Profile → Add a friend**, type Sara's username, tap search: her name shows. Tap
   **Send request**: it says "Request sent" with **Cancel request**.
4. Sara's phone gets the push "Friend request: Youssef sent you a friend request." and it is in
   her notifications. **Profile** shows "Youssef sent you a friend request" with **Accept** /
   **Decline**.
5. Sara taps **Accept**: Youssef is in her friends, and Youssef gets "Friend request accepted".
   In the console `users/<Sara>/friends/<Youssef>` and `users/<Youssef>/friends/<Sara>` both
   exist and `friendRequests/<Sara>` is empty. Both can now invite each other on New outing.
6. Send another request and **Decline** it (or **Cancel** it as the sender): the request is gone
   and nobody becomes a friend.

## Change #11: Friends page, remove and block

Needs `api/friends/remove` on Vercel and the current rules.

1. Sara's phone: a friend request push from Youssef opens **Friends**, where she can **Accept**.
2. Youssef: **Profile → Friends**, ⋮ on Sara → **Remove**. In the console
   `users/<Youssef>/friends/<Sara>` and `users/<Sara>/friends/<Youssef>` are both gone.
3. Add Sara again, then ⋮ → **Block**: she leaves both lists and shows under **Blocked**
   (`users/<Youssef>/blocked/<Sara>`).
4. Sara searches Youssef's username: nobody is found, and Youssef isn't in her invite pickers.
5. Youssef taps **Unblock**: Sara can find him and send a request again.

## Change #14: the whole workflow, end to end

One run from invite to settled with two members who are friends and the Café Nile manager,
including one online payment with points and one cash payment. Online payment is simulated (no
real money moves).

Before you start:
- Live mode: `.env` has `DATABASE_URL`, `FIREBASE_API_KEY` and `BACKEND_URL`. The current
  `database.rules.json` is published and the backend is deployed (`<BACKEND_URL>/api/health` shows
  `firebase: true`).
- Two devices: phone A (Youssef, the organizer) and phone B or an emulator (Sara, later the
  manager). Run with `flutter run` (on Windows with `GRADLE_USER_HOME=C:\g`).
- Accounts: run `dart run tool/test_accounts.dart` and follow what it prints (Youssef and Sara sign
  up in the app with usernames `youssef` and `sara`; the admin makes `nile@5rooga.test` in the
  console). Then run it again with the manager's and Youssef's uids:
  `dart run tool/test_accounts.dart <manager uid> <Youssef uid>`, and add the entries it prints
  (the manager profile, `venueManagers/cafe-nile`, and 240 points for Youssef).
- The script only prints steps; it never writes to Firebase.

**Friends**

1. Phone A (Youssef): **Profile → Add a friend**, type `sara`, search, **Send request**.
2. Phone B (Sara): the request shows ("Youssef sent you a friend request"). Tap **Accept**. In the
   console `users/<Youssef>/friends/<Sara>` and `users/<Sara>/friends/<Youssef>` both exist.

**Working hours**

3. Phone B: sign out, sign in as `nile@5rooga.test` (lands on **Bookings**). **Venue → Working
   hours**: every day is open 12:00 PM – 1:00 AM (set it if empty). Sign out and sign in as Sara.

**Invite and vote**

4. Phone A: **Home → New outing**. Name `E2E test`, a day this week at **8:00 PM**, under
   **Where?** tick **Café Nile** and **Zamalek Smash Padel**, under **Who's coming?** tap **Sara**,
   **Create outing**. (Optional: pick 3:00 AM first: Café Nile says "Closed then".)
5. Phone B (Sara): the invite shows on Home within seconds. Open it, **Join outing**, tap
   **Café Nile** to vote.
6. Phone A: tap **Café Nile** to vote, then **Go with Café Nile → Close vote**. Both phones move to
   the order step.

**Order, booking, deposits** (change #20: nobody pays before the venue accepts)

7. Both phones: **Order from the menu**, add a dish each (Sara also adds one dish as **shared**),
   **Confirm my order**. When the second order is in, both show "Waiting for Café Nile to accept
   the booking." and the **Request** step. There is no pay button yet.
8. Phone B: sign out, sign in as `nile@5rooga.test`. **Bookings** lists `E2E test`. Open it,
   **Accept** → **Accept booking**. Phone A moves to **Deposits** within seconds ("Café Nile
   accepted the booking..."). Sign Phone B back in as Sara.
9. Both phones: **Pay my deposit** → "How do you want to pay your deposit?" → **Card** → the sheet
   says "Opens Paymob's card page … Test mode" → **Pay 200 EGP** → pay on the Paymob page with the
   test card (see change #19). Back in the app the button
   leaves "Waiting for the payment…" by itself. After the last deposit both show "You are booked
   at Café Nile".

**Bill and payments**

10. Phone A: **View bill → Close the bill → Close the bill**. Check by hand: each share = own dish
    + half the shared dish + its part of service (12%) and VAT (14%) − the 200 EGP deposit, and
    the shares add up exactly to "Left to pay".
11. Phone A (card with points): **Use points** is on. Tap **Pay … EGP**; under **Card** the sheet
    says "… with 200 points · earn … points". Pick **Card**, confirm and pay on the Paymob page with
    the test card. Back in the app the button changes to "Paid … EGP by card" by itself. The amount
    is the share minus 20 EGP; the points earned are 1 per full 10 EGP paid. Console:
    `outings/<id>/paymentStatuses/<Youssef>` is `paidOnline`, and `loyalty/<Youssef>/points` is
    240 + the deposit's 20 − 200 + the points earned.
12. Phone B: sign out, sign in as Sara, open the bill. **Change → Cash → Pay … in cash → Yes, cash**.
    Her status says "Cash pending · venue to confirm".
13. Phone B: sign out, sign in as `nile@5rooga.test`, open the booking. Under **Payments** Youssef
    is "Paid online" and Sara has **Confirm cash**. Tap it → **Yes, received**.
14. Settled: the booking says "Everyone has paid. Settled.", phone A shows the outing as settled
    (Outings tab → **Past**, "You paid … EGP"), and in the console `outings/<id>/status` is
    `settled`.

Change #14 is done when steps 2, 9, 11, 13 and 14 pass.

Report back: the step that failed and what you saw (the SnackBar text, the shares, the points, or
the console value).

## Change #22: Change password and the Profile tab

1. Sara: **Profile** shows her photo, name, @username and "Member since", the points card, then
   ACCOUNT, FRIENDS, REWARDS, ABOUT and Sign out.
2. **Change password** with a wrong current password: "Your current password is wrong." stays in
   the sheet.
3. Again with the right one and a new password (twice): "Password changed." The app stays signed
   in (close and reopen it: still signed in). Sign out and sign in with the new password.
4. A manager: **Venue settings → Change password** works the same way.

## Change #19: Card (Paymob test mode), InstaPay and Cash

No real money moves: Paymob's **test** keys and test cards only.

Before you start:
- Paymob account in **Test mode**. In Vercel add `PAYMOB_SECRET_KEY` (`egy_sk_test_...`),
  `PAYMOB_PUBLIC_KEY` (`egy_pk_test_...`), `PAYMOB_CARD_INTEGRATION_ID` (the test Online Card
  integration) and `PAYMOB_HMAC_SECRET`, then redeploy. `<BACKEND_URL>/api/health` shows
  `"paymob": true`.
- Publish the current `database.rules.json` (it allows `instapayPending` and the venue's
  `instapay` address).
- Since #20, `deposits` means "the venue accepted": the last deposit books the outing. An outing
  made under the old flow that is still at `deposits` (or `pendingVenue` with deposits paid) would
  be booked without the manager's OK. Rebuild the data with `tool/fresh_database.dart` first
  (README, "Fresh test data").
- Vercel sets `VERCEL_PROJECT_PRODUCTION_URL` itself; Paymob's callback goes there. Without it,
  or without a Paymob key, the app turns card off: Card is greyed out and deposits and shares are
  paid by InstaPay (or cash at the end).
- Live app with `BACKEND_URL`, Youssef and Sara on a booked outing at Café Nile, the Café Nile
  manager signed in on another device.

Steps:
1. Manager → Venue → **InstaPay address** → `cafenile@instapay` → Save. Console:
   `venues/cafe-nile/instapay` is `cafenile@instapay`.
2. Youssef closes the bill. Sara opens the bill → **Pay … EGP** (since #29): three choices
   **Card · InstaPay · Cash at the venue**. Pick **InstaPay**: the sheet says "Send … EGP to
   cafenile@instapay, then tap below." (copy button next to it; points are for card only).
3. Sara taps **Yes, I sent it**. Her button says "InstaPay pending ·
   venue to confirm"; console `outings/<id>/paymentStatuses/<Sara>` = `instapayPending`.
4. Manager → the booking → Sara's line shows **Confirm InstaPay** → Yes, received. Console:
   `paidInstapay`; Sara's bill says "Paid by InstaPay".
5. Youssef (points on) taps **Pay … EGP** → picks **Card** → the sheet says "Opens Paymob's card
   page … Test mode" → **Pay … EGP**. The browser opens `accept.paymob.com/unifiedcheckout/...` and the app's button says
   **Waiting for the payment…**.
6. On the Paymob page pay with the test card: Mastercard `5123 4567 8901 2346`, name
   `Test Account`, CVV `123`, expiry `12/25` (if refused as expired, any future date); enter the
   test OTP if asked. The browser lands on "Payment received. Go back to 5rooga."
7. Back in the app (no tap needed): within a few seconds the button says "Paid … EGP by card" and
   the points changed. Console: `paymentStatuses/<Youssef>` = `paidOnline`,
   `paymobTransactions/<transaction id>/result` = `paid`, `pointsHistory/<uid>/<id>_share` exists.
   Vercel logs show `POST /api/payments/paymob/webhook` 200. If everyone has paid, the outing is
   `settled`.
8. Failed card: repeat on another outing with Paymob's declined test card (Paymob docs, test cards)
   → the page says it didn't go through, the app keeps waiting; tap **Cancel** next to "Finish
   paying on the card page" and the choices come back. Nothing changed in the console.
9. Deposit by card: on a new outing at a venue with a deposit, after the venue accepts, **Pay my
   deposit** → **Card** → **Pay 200 EGP** → Paymob page → test card → `depositsPaid/<uid>` =
   `true`.
10. Without the Paymob keys (remove one in Vercel, redeploy): paying by card says "Card payments
    aren't set up yet. You can pay by InstaPay or cash." Put the key back.
11. Security: `curl -X POST "<BACKEND_URL>/api/payments/paymob/webhook?hmac=wrong" -H
    "Content-Type: application/json" -d '{"obj":{}}'` → 401 `BAD_HMAC`, nothing written.

Report back: the step that failed and what you saw (button text, console value, Vercel log line).

## Change #28: venue payment policy

Needs: the new `database.rules.json` published and the backend deployed (Vercel).

1. As the Sakia Rooftop manager, Venue → **Payment before the booking** → **Full** (keep "Guests
   order ahead" on). Console: `venues/sakia-rooftop/paymentPolicy` = `full`. Explore and New outing
   show "Pay in full before".
2. As Youssef, plan an outing there with one friend; both order, then the request goes to the venue.
3. The manager accepts → console: `outings/<id>/status` = `deposits` and `outings/<id>/prepay`
   has one amount per person (piastres) that adds up to the pre-order with service and VAT.
4. Youssef: **Pay my share now** → the sheet shows "Your pre-order share" → Paymob test card →
   `depositsPaid/<uid>` = `true`. When the friend pays too, the outing is `confirmed`.
5. At the table, add a dish → close the bill: "Paid before" is taken off and only the extra is left.
6. Switch the venue to **At venue**: a new outing is booked straight after the venue accepts, with
   nothing to pay before. **Deposit** works as before ("100 EGP deposit").

Report back: the step that failed and what you saw.

## Change #29: choose how to pay first

Needs: the new `database.rules.json` published and the backend deployed (Vercel).

1. On an outing at a venue with a **Deposit**, after the venue accepts, Youssef taps **Pay my
   deposit** → "How do you want to pay your deposit?" shows **Card** and **InstaPay** (no cash).
2. Pick **InstaPay** → the venue's address and amount → **Yes, I sent it**. Console:
   `outings/<id>/depositsPending/<uid>` = `true`; the app says "Waiting for <venue> to confirm".
3. Manager → the booking → Deposits → Youssef's line shows **Confirm InstaPay** → Yes, received.
   Console: `depositsPaid/<uid>` = `true`, `depositsPending/<uid>` gone. After the last deposit the
   status is `confirmed`.
   After step 2 the manager also got "Payment to confirm: Youssef sent the deposit for … by
   InstaPay." (inbox and push).
4. The friend picks **InstaPay** too and taps **Yes, I sent it**. Manager → their line →
   **Confirm InstaPay** → **Not received**. Console: `depositsPending/<uid>` gone; the friend sees
   **Pay my deposit** again and picks **Card** → Paymob page as before.
5. After the bill is closed, **Pay … EGP** asks Card / InstaPay / **Cash at the venue**, then opens
   the matching step (card confirmation, InstaPay address, or "Pay in cash?").
6. Without the Paymob keys (remove one in Vercel, redeploy): on a new outing after the venue
   accepts, **Pay my deposit** still opens the choices with **Card** greyed out ("Card payments
   aren't set up yet"); InstaPay works as in steps 2-3. Put the key back.

Report back: the step that failed and what you saw.

## Change #26: AI picks a model Google still has

Needs: the backend deployed with `GEMINI_API_KEY` (no `GEMINI_MODEL`).

1. In the app use **Suggest places** (New outing) once. It answers with places.
2. Vercel → the project → **Logs**: the line "Gemini answered with …" names the model. If Google
   answered 404 for the default model, "Gemini picked model …" comes first: the newest "flash"
   model from `models.list`. The next request uses it straight away, without a 404.
3. With `GEMINI_MODEL` set to a name that doesn't exist (then redeploy), the suggestions still
   come: the log shows the 404, then "Gemini answered with" another model. Remove it again.

Report back: the model name in the log, or the error the app showed.

## Change #27: Paymob gets the real billing data

Needs: the backend deployed with the Paymob test keys, and a member with a mobile (#31).

1. As that member start a card payment (deposit or share). The Paymob page opens: the intention
   was accepted with the member's real email and mobile (sent as `+2010…`).
2. Paymob dashboard (Test mode) → **Transactions** / **Orders** → the new order: the billing email
   and phone are the member's own (not `NA` or the placeholder).
3. If it fails instead, the app's message says "Couldn't start the card payment (Paymob <status>:
   <reason>)" and Vercel's log has "Paymob intention failed" with Paymob's answer. Write down the
   reason (e.g. a phone format Paymob refuses).

Report back: whether Paymob accepted the `+20` mobile, or the exact reason it gave.
