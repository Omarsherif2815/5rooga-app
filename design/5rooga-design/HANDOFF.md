# 5rooga — Match Day design handoff (for Claude Code)

Flutter app (Android + iOS), Material 3. Light theme is the default; dark is optional (Profile › Theme: Light / Dark / System).
The `screens/*.html` files are the visual source of truth (each file shows every screen twice: light row, then dark row —
the dark row is the same markup with the `.dark` class). Open them in a browser, or read the markup for exact copy,
spacing and states. `assets/5rooga-v4.css` holds every token and component style; `assets/5rooga-scenes.css` holds the venue scenes.

## How to use this with Claude Code
Put this folder in the Flutter repo (e.g. `design/`), then ask Claude Code something like:
> "Read design/HANDOFF.md and design/screens/*.html. Copy design/flutter/app_theme.dart to lib/theme/app_theme.dart
> (add google_fonts to pubspec), wire buildTheme(Brightness.light/dark) into MaterialApp, then build the
> custom widgets listed below, then implement the screens in the order of the screen map. Match copy, states and both themes."

## Tokens
| Token | Light | Dark | Use |
|---|---|---|---|
| bg (surface) | #F3F1EC | #0E141A | screen background |
| s1 (card) | #FFFFFF | #161F28 | cards, sheets |
| s2 (fill) | #EAE7E0 | #1F2A35 | skeletons, segmented track |
| line | #DEDAD1 | #2A3540 | 1 dp dividers (outlineVariant) |
| edge | #8C8579 | #7A8794 | input borders (outline, ≥3:1) |
| tx | #15202B | #EDF0F3 | onSurface |
| mu | #58636E | #A2AEBA | secondary text (≥4.5:1) |
| br (primary) | #2E6A4F | #6FC29A | next-step buttons; onPrimary #FFFFFF / #0B1A12 |
| brt (primaryContainer) | #DCEBE2 | #193326 | tonal buttons, selected |
| sb (scoreboard) | #18232F | #0A0F14 | scoreboard panels, headers, bottom bar; text #F3F1EC, muted #A9B4C0 |
| tile | #0F1820 | #151E27 | flip-digit tiles |
| amb (tertiary) | #F0B94A | #F0B94A | money/create buttons, flip digits, points; text on it #15202B |
| ambd | #8A5B0B | #F0B94A | amber used as text on light |
| ok / okt | #2B7A4B / #E0EFE5 | #79C695 / #173023 | paid, booked |
| wa / wat | #93590E / #F6E7D0 | #E6A955 / #36291A | pending |
| er / ert | #A9382D / #F5DFDB | #EF8D80 / #3A2220 | error, not accepted |
| paper | #FFFFFF | #F2EFE9 | receipts stay light in dark mode |
| person colours | You #79A9E0 · Sara #E896A8 · Omar #AE9BE0 · Ali #93C98B · Mariam #E7BE84 | same | avatar fill, bill slice, votes; always with the initial in #15202B |
| extra person colours (big groups) | #8FCFCB #D9B4E8 #F0A884 #B8C77A #9DB4C8 #E8C6A0 #C7A2A2 | same | guests 6–12 |

Type: **Barlow Condensed** (700, uppercase) for headlines, labels, buttons and all amounts (tabular figures);
**Barlow** 400/500/600 for body. Arabic: Cairo Bold (headlines) + IBM Plex Sans Arabic (body), digits stay Barlow Condensed.
Sizes: display 50 · headline 30–38 · title 20 · body 15 · small 13 · label 12 caps +12% · amount XL 52.
Radius: 6 chips · 12 controls · 16 cards · 18 scoreboards · 26 sheets · round = people only. Elevation 0 everywhere
(surfaceTintColor transparent); only the amber FAB and sheets cast a shadow. Spacing 4 dp grid, screen edge 20, taps ≥ 48 dp.
Icons: Material Symbols Rounded 24, outlined; filled only for the selected tab.

## Custom widgets (everything else is stock Material 3)
1. **ScoreboardPanel** — navy container, header strip (label left, amber value right), rows with condensed uppercase names; `lead` row tinted amber.
2. **FlipDigits** — one tile per character, split line at 50%, amber text; sizes s / m / l. One per screen, max.
3. **VenueScene** — the line-up drawn as the venue: `cafe` (round tables, 2–4 seats), `restaurant` (dining table, seats on both sides + head),
   `padel` (court, 4 + bench), `bowling` (lanes, ≤6 per lane, turn order), `escapeRoom` (rooms, ≤6 per room). Seats placed by formula.
   Group rules: ≤8 full avatars + names; 9–16 small avatars, initials, name on tap, "still to do" summary below; >16 split into units with a pager.
   Each seat: avatar (person colour + initial) + status badge (check / clock / cake).
4. **StadiumTicket** — green or amber strip, title, 3-field grid (TABLE · ADMIT · KICK-OFF), perforated stub with notches + decorative barcode. Invite, booking, paid stub.
5. **MatchTimeline** — 5 segments: Vote · Order · Deposit · Booked · Bill (done = green, now = amber, failed = red), label under each.
6. **Receipt** — paper card, dotted leaders, torn bottom edge (ClipPath); **SplitBar** — one slice per payer, width = share, label "A 908".
7. **LiveFeed** — time + event rows for the live table.
8. **StatusChip** — tinted chip, icon + word, never colour alone.

## Screen map (file → screens)
- Accounts.html — 1 Sign in (+error/loading), 2 Sign up (live username check), 3 Complete profile (+mobile error, photo sheet)
- Home.html — 4 Home (+empty, loading/error), 19 Notifications
- Explore.html — 5 Explore league table (+offline cache, no results/location off/error), 6 Venue details
- Plan.html — 7 Outings tab, 8 New outing (padel court squad), 9 Suggest places (answer, loading, no match/error)
- Outing.html — 10 Outing details (organizer/ordering, not accepted, booked ticket, loading/error)
- VenueScenes.html — VenueScene for café, restaurant, 12-person long table, padel + bench, bowling 2 lanes, escape 2 rooms
- VoteMenu.html — 11 Vote scoreboard, 12 Menu + dish sheet, 13 Order review
- Deposit.html — 14 Deposit (+InstaPay pending), 15 Live table (match centre)
- Bill.html — 16 Bill (full time) + How it splits sheet, 17 Who pays 0? sheet, empty/loading/error
- Pay.html — 18 Pay (card + points, InstaPay, cash pending, confirm checkout, paid stub)
- Profile.html — 20 Profile, 21 Edit profile + Change password, 22 Friends, 23 Rewards
- VenueBookings.html — 24 Bookings, 25 New request + reject sheet, empty/error
- VenueBooking.html — 25 On the day (guests + kitchen ticket), confirm payments, settled
- VenueMenu.html — 26 Menu editor, 27 Dish editor, 28 Venue settings
- Main.html / Components.html — design system and component sheet

## Money and rules
- Money always "780 EGP", "2,333 EGP", "−400 EGP" (true minus), whole pounds.
- Split: own items + equal part of shared dishes + exceptions, then service 12% on that, VAT 14% on (part + service), minus own deposit;
  round each share to whole pounds and give leftover pounds to the biggest share so the total is exact.
- Points: 1 per 10 EGP paid by card; 100 points = 10 EGP off, used in blocks of 100.
- Statuses — outing: Voting, Ordering, Deposits, Waiting, Not accepted, Booked, Bill open, Settled, Cancelled;
  payment: Not paid, Cash pending, InstaPay pending, Paid by card, Paid in cash, Paid by InstaPay, Birthday (pays 0).
- Layouts use start/end (Directionality) so Arabic RTL mirrors; chevrons/back arrows mirror.
- Photos in the mocks are placeholders.
