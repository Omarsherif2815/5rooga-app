# 5rooga (package: rooga)

Flutter app (Android + iOS) for splitting the bill when friends go out in groups in Egypt (ages 18–35).
Everyone orders from the venue's menu in the app, and the bill splits itself exactly.
University course project, built by one developer. Keep code simple and readable over clever.

Two user types:
- **Members**: a group of friends; one of them is the **organizer** of each outing.
- **Venue managers**: restaurants, cafés, padel courts, bowling, escape rooms.

## Tech stack (do not add other packages without asking me first)
Follows `5rooga — Implementation Plan.md` and the course lectures.
- Flutter stable, Dart 3, Material 3 (`useMaterial3: true`)
- State: `provider` (ChangeNotifier, `MultiProvider`, `ChangeNotifierProxyProvider`)
- Navigation: Navigator named routes with `onGenerateRoute`; ids travel as route arguments
- Fonts: `google_fonts` (IBM Plex Sans + IBM Plex Mono, bundled)
- Photos: `image_picker`, uploaded to Cloudinary (from phase 1)
- Backend, phase by phase as in the plan:
  - Firebase **REST** with `http`: Auth REST (email/password) and Realtime Database (no Firebase SDK
    except `firebase_core` + `firebase_messaging` in phase 5)
  - Vercel API (`backend/`): Gemini, payments, notifications. Secrets only in Vercel env vars
  - `.env` via `flutter_dotenv` (never committed), `shared_preferences`, `hive` for caching
- Added in phase 0 (approved by the plan): `http`, `flutter_dotenv`, `shared_preferences`,
  `hive`, `hive_flutter`, `geolocator`, `intl`
- `.env` (from `.env.example`) holds DATABASE_URL etc. Without a DATABASE_URL the app uses fake data.
- Screens use fake data until the phase that replaces it.
- Tests: `flutter_test`

## Commands
- Run: `flutter run`
- Before saying a task is done, run all three and fix any problems:
  - `dart format .`
  - `flutter analyze` (must show no issues)
  - `flutter test` (must pass)

## Project structure
```
lib/
  main.dart
  app.dart                  # AppProviders (MultiProvider) + MaterialApp, light/dark theme
  router.dart               # Routes (names) + onGenerateRoute; screens read ids with
                            #   ModalRoute.of(context)!.settings.arguments
  theme/
    app_theme.dart          # ThemeData for light and dark
    app_colors.dart         # ThemeExtension<AppColors> (extra colours below)
    app_spacing.dart        # spacing + radius constants
  models/                   # one file per model, each with toJson/fromJson; models.dart exports
                            #   them; json.dart has the database JSON helpers (sets as {id: true})
  services/                 # env, db_api (Realtime Database REST), venues_api, fake_data; later
                            #   auth_api, backend_api,
                            #   cloudinary_api, local_cache
  providers/                # ChangeNotifiers: settings, user, outings, venues, payments
  logic/                    # pure Dart, no Flutter imports, unit-tested
    money.dart              # Money stored as int piastres, formatting "780 EGP"
    bill_split.dart         # the split (with bill.dart, largest_remainder.dart, explain_share.dart)
    points.dart             # paying a share: cash/online, points earned and redeemed
  screens/                  # one folder per area
    welcome/ shell/ home/ explore/ inbox/ profile/ new_outing/ outing/ menu/ bill/ venue/ dev/
  widgets/                  # shared widgets (TicketCard, SplitBar, StatusChip, PersonAvatar, ...)
backend/                    # Vercel project (root dir `backend`): api/health.js, later AI, payments, notify
seed/database.json          # venues + menus to import in the Firebase console (dart run tool/make_seed.dart)
test/                       # logic/ (bill_split_test, points_test, ...), providers/, screens/

Routes: `/auth` (start and logout, via pushReplacementNamed), member tabs `/`, `/explore`, `/inbox`,
`/profile`, pages `/new-outing`, `/outing`, `/bill`, `/menu`, and venue manager routes under `/manage`.
design/                     # PNG screenshots of the approved design, use as visual reference
```

## Design system: "Ledger" (the receipt, made friendly)
Calm and trustworthy like a banking app: deep teal on cool greys. Signature details:
receipts and invites cut like tickets, each friend has their own colour, brass colour for points.
Screenshots of the approved screens are in `design/`. Match them.

### Colours
Never hard-code colours inside widgets. Use `Theme.of(context).colorScheme` and the `AppColors` extension.
Every screen must work in both light and dark mode.

ColorScheme:

| Role | Light | Dark |
|---|---|---|
| primary | #0A5868 | #84D2E4 |
| onPrimary | #FFFFFF | #00363F |
| primaryContainer | #CDEBF2 | #004E5C |
| onPrimaryContainer | #001F26 | #CDEBF2 |
| surface (cards, sheets, nav bar) | #FFFFFF | #151F24 |
| onSurface | #121D24 | #DDE4E8 |
| onSurfaceVariant (secondary text) | #44535C | #A9B8BF |
| surfaceContainer (avatars, tracks, date boxes) | #EAF0F3 | #1E2A30 |
| outline (control borders) | #73838C | #8A9BA4 |
| outlineVariant (dashed lines, dividers) | #D5DEE3 | #2A3840 |
| error | #B3261E | #FFB4AB |
| onError | #FFFFFF | #690005 |

Scaffold background (behind the cards): light #F5F7F9, dark #0D1418.

AppColors (ThemeExtension):

| Token | Light | Dark |
|---|---|---|
| success (text, icons) | #1B6E3E | #7FD6A0 |
| successContainer / onSuccessContainer | #D5F0DE / #11522C | #1D4A31 / #C4F0D3 |
| warning (text, e.g. "Not paid") | #8A5300 | #FFB95C |
| warningContainer / onWarningContainer | #FDEBD3 / #6B4000 | #4A3410 / #FFDDB0 |
| brassContainer / onBrassContainer (points) | #FBE7B0 / #3D2C00 | #4A3A10 / #FBE7B0 |
| brassAccent (progress bar on points card) | #FBE7B0 | #F2C46D |
| pointsCard background / text / muted text | #0A5868 / #FFFFFF / #CDEBF2 | #004E5C / #E6F7FA / #A8DCE7 |
| person1 / onPerson1 | #0A5868 / #FFFFFF | #84D2E4 / #00363F |
| person2 / onPerson2 | #E0A43A / #121D24 | #F2C46D / #3D2C00 |
| person3 / onPerson3 | #7CC4D2 / #001F26 | #4FA3B4 / #00242B |

Person colours are assigned to group members in order and repeat after 3.
Person colours are also used in the split bar. Never use colour alone to show a status: always add a text label.

### Typography
- **IBM Plex Sans** for all text. Weights 400, 500, 600.
- **IBM Plex Mono** (weight 600) ONLY for money amounts and dates/day numbers.
- Sizes: app bar title 18/600 · page heading 24/600 · section title 15–16/600 · body 15/400–500 · secondary 13/400 · overline 12/600, letter spacing 1.4, uppercase (e.g. "LEFT TO PAY") · nav label 12.
- Big amounts: "Left to pay" 34 Mono 600 in primary colour; points balance 44 Mono 600.
- Put these in the TextTheme; add a small helper (e.g. `context.amountStyle(size)`) for Mono amounts.

### Shape and spacing
- Radius: 8 (status chips, small boxes) · 12 (SegmentedButton, inputs, small buttons) · 14 (main FilledButton) · 16 (cards) · 20 (points card) · 24 (top corners of the bottom payment panel).
- Spacing scale: 4, 8, 12, 16, 24. Screen side padding 16. Gap between cards 12–14.
- Cards: no border. Light mode uses a very soft shadow; dark mode uses no shadow (the lighter surface separates it).
- Main buttons: height 56 (pay) or 52. List rows: 56 high (ListTile).

### Components (Material 3 only)
Use: NavigationBar, Card, ListTile, FilledButton, FilledButton.tonal, OutlinedButton, TextButton,
SegmentedButton, Switch, FilterChip, Badge, SearchBar, LinearProgressIndicator.
No custom painters, no third-party UI kits, no heavy animations.

Shared widgets to build in `lib/widgets/`:
- **TicketCard**: a Card split into a top and bottom part by a dashed line, with a half-circle notch
  on each side of the line. Build it with a Stack: two 22 dp circles filled with the scaffold
  background colour, plus a dashed line. Used for the bill summary, the outing card, and invites
  (invites use a vertical cut before the Join button).
- **SplitBar**: a 12 dp tall row of rounded segments, one per person, width proportional to their share,
  4 dp gaps, coloured with person colours. People who pay 0 are left out. Needs a Semantics label.
- **StatusChip**: 28 dp high, radius 8, container colour + text (Paid, Not paid, Cash pending, Birthday, Booked, Deposits, Planned).
- **PersonAvatar**: 36 dp circle with the first letter, person colour.
- **AmountText**: formats Money as "780 EGP" in Plex Mono.

### Accessibility (hard rules)
- All text and controls meet WCAG AA contrast (4.5:1 for text). The colours above already pass. Don't invent new ones.
- Touch targets at least 48 × 48 dp.
- Icon-only buttons need a tooltip/semantic label.
- Status is never shown by colour alone.

## Content rules
- Money always written as "780 EGP" (number, space, EGP). Thousands with a comma: "2,333 EGP". Discounts with a minus sign: "−400 EGP".
- Egyptian first names in fake data: Youssef (the current user, shown as "You"), Sara, Omar, Ali, Mariam.
- All venue names are invented (Café Nile, Strike Alley Maadi, Zamalek Smash Padel, The Locked Room). No real brands or logos.
- English UI for now; keep strings easy to translate to Arabic later (no text baked into images).

## Bill-split rules (core logic, must be unit-tested)
Lives in `lib/logic/` (`bill_split.dart`, `points.dart`), pure Dart, no Flutter imports.

- Store all money as **int piastres** (1 EGP = 100 piastres). Never use double for money.
- Each person pays: their own items + an equal part of shared items + their part of service and VAT − their own paid deposit.
- **Service** = 12% of subtotal.
- **VAT** = 14% of (subtotal + service).
- Service and VAT are split in proportion to each person's item total.
- **Exceptions** (e.g. a birthday): the person pays 0; their part is split equally among the others.
- **Rounding**: shares are shown in whole EGP. Round with the largest-remainder method so the shares always add up exactly to the amount left to pay. No piastre may be lost or created.
- **Deposits**: each person's paid deposit is subtracted from their own share.
- **Payment**: each person pays in cash (status "Cash pending" until the venue confirms) or online.
- **Points**: online payments only. Earn 1 point per full 10 EGP actually paid (floor). 100 points = 10 EGP off. Points are redeemed in blocks of 100. A share can't go below 0.

Reference example (must be a test):
- Subtotal 2,140 · Service 12% 257 · VAT 14% 336 · Deposits paid −400 · Left to pay 2,333 EGP
- Shares: You 780 (not paid) · Sara 645 (cash pending) · Omar 0 (birthday) · Ali 908 (paid online)
- Deposits are 200 EGP each; Sara and Ali have paid theirs, You and Omar haven't.
  So before deposits: You 780, Sara 845, Ali 1,108 (= 2,733 = subtotal + service + VAT).
- You pay online using 200 points (−20 EGP): pay 760 EGP and earn 76 points.
- Invent item prices for the test so these totals come out exactly. If that turns out to be impossible
  with the rules above, stop and tell me instead of changing the rules.

## How to work with me
- Plan first for anything bigger than a small fix, and wait for my OK before writing code.
- Work in small steps; one feature per step. Tell me which files you changed.
- Follow the phases in `5rooga — Implementation Plan.md`; keep fake data until a phase replaces it.
- If something in this file is unclear or seems wrong, ask instead of guessing.