# Course requirements checklist (CSEN1114, Winter 2026)

Every row must be met by Dec 15. Never cut a row marked **Required**.
Status: ✅ built (code + automated tests) · 🔨 not built yet · ⚠️ needs the user (a key, a console step or a live check on a device; the steps are in `docs/live-checks.md`, except the Rules Playground matrix P6-T3, which is in `README.md` → Security rules).
The "How" column says where in the app each row is met.

| # | Requirement (from the project description) | How 5rooga meets it | Status |
|---|---|---|---|
| A1 | Consistent modern design, usable forms, input validation, feedback | Match Day design (Material 3, light and dark, chosen on Profile); validated sign-in/up, edit profile, add friend, dish, new outing and reject-reason forms; SnackBars, confirm sheets | ✅ |
| A2 | Responsive/adaptive layouts, loading/empty/error states, smooth interactions | Loading, empty and error-with-Retry states on Home, Outings, Bookings, Explore, Rewards, venue pages, Profile and the outing pages (`LiveOuting`); NavigationRail from 600 dp (`nav_scaffold.dart`, tablets and landscape) | ✅ ⚠️ live checks P6-T1, P6-T2 |
| B1 | Firebase Auth: register, login, logout, persistent session | Auth REST; session in shared_preferences, refreshed before expiry; logout on Profile and Venue settings | ✅ ⚠️ live check P1-T10 |
| B2 | Editable profile with profile image; roles/permissions | "Complete your profile" after sign-up (a valid Egyptian mobile is required; the venue manager calls guests from the booking); Edit profile (name, mobile, bio, favourite places for the AI, dietary notes); Change password (current + new, Firebase `accounts:update`); photo by camera/gallery; roles member / venue manager (route guards + rules) | ✅ ⚠️ Cloudinary for photos |
| C1 | Persistent data in Realtime Database | users, usernames, friendRequests, venueManagers, venueGuests, venues, menus, outings (with deposits, InstaPay deposits pending and the frozen full prepayments), userOutings, notifications, loyalty, pointsHistory | ✅ |
| C2 | Media storage + at least one REST API | Cloudinary ("any other storage backend") + our Vercel REST API (payments, AI, notify) + Gemini through it | ✅ ⚠️ Cloudinary preset, Vercel deploy + env vars |
| C3 | Database design, authorization, security rules | `database.rules.json` (final phase-4 version), architecture §1 and §9 | ✅ ⚠️ publish rules + Rules Playground matrix (P6-T3) |
| D1 | Provider + StreamProvider for a meaningful live stream | MultiProvider + proxies; `StreamProvider<Outing?>` on the outing, bill, menu and booking pages; `StreamProvider<List<Outing>>` for the manager's bookings (SSE) | ✅ ⚠️ two-device check P3-T9 |
| D2 | Async loading, error handling, real-time UI | Loading/error getters, `ErrorSnackListener`, live streams with reconnect and polling fallback | ✅ |
| E1 | Several screens, structured routing, parameters, protected routes, back navigation | Named routes + onGenerateRoute, ids as arguments, auth/role guards, `SessionRedirect` | ✅ |
| F1 | Functional AI through an LLM API on real app data | Gemini: organizer's sentence → split exceptions (Bill → Review); venue suggestions from the group's description over the venues and menus in the database (New outing → Suggest places); manual fallback on both | ✅ ⚠️ `GEMINI_API_KEY` in Vercel, live checks P4-T10, P5-T7 |
| G1 | Camera and/or gallery; upload and display images | Profile, dish and venue cover photos (image_picker → Cloudinary) | ✅ ⚠️ Cloudinary, live check P1-T9 |
| G2 | One more device capability | GPS: "Near me" on Explore, "Use my location" for a venue | ✅ |
| H1 | FCM event-driven notifications | Backend `/api/notify` (11 events, venue managers included), called by the app after each event (a booking request outside working hours is turned down with bookingRejected) and by the Paymob webhook when the last online share settles the bill; `/api/friends/request` and `/accept` send friendRequest and friendAccepted | ✅ ⚠️ `flutterfire configure`, `FIREBASE_SERVICE_ACCOUNT`, live check P5-T5 |
| H2 | Foreground and background handling; tap opens the right screen | Foreground SnackBar with Open (`onMessage`); background: the system shows it, and `onBackgroundMessage(pushInBackground)` is registered as in lecture 8; `onMessageOpenedApp` / `getInitialMessage` → `deep_links.dart` → the outing, bill or booking, Friends for friend requests, otherwise the Notifications screen | ✅ ⚠️ live check P5-T8 (Android) |
| I1 | Hive / SharedPreferences for settings, drafts or cache | Session (shared_preferences); venue cache + cart drafts (Hive) | ✅ |
| J1 | One complete workflow between two accounts | Member plans and books → manager accepts → orders at the table, "Served" → bill closed → pay by card (Paymob test mode) / InstaPay or cash confirmed by the manager → settled | ✅ ⚠️ live check P4-T11, rehearse `docs/demo-script.md` |
| J2 | Persisted and updated in real time | Realtime Database + SSE streams + StreamProvider | ✅ ⚠️ two-device check P3-T9 |
| Opt | Optional extras | search/filtering ✅, card payments (Paymob test mode) with points, InstaPay ✅, offline cache ✅, accessibility ✅, deep link from push ✅ | |

## Deliverables (Dec 15)

| Deliverable | Where | Status |
|---|---|---|
| Working app + full source in Git | repo (GitHub, `main`) | ✅ pushed |
| README: install, config, testing, no secrets | `README.md`, `.env.example`, `backend/README.md` | ✅ ⚠️ fresh-clone check P6-T6 |
| Report: app idea, user requirements, sequence diagrams, DB structure, screenshots | Claude Doc "5rooga — Project report" (export to PDF to submit); technical detail in `docs/report.md`; screenshots in `docs/screenshots/` | ✅ ⚠️ user checks the monetization model and exports the PDF |
| 5-minute pitch + 15-minute live demo | Slides "5rooga — pitch" (speaker notes); runbook `docs/demo-script.md` | ✅ ⚠️ user rehearses once and records a backup video |

## Grading weights (to prioritise)

UI/UX 15% · Auth/backend/DB 15% · Provider/StreamProvider/navigation 15% · **AI 15%** ·
User interaction + push 15% · Idea/monetization 10% · Media/device/local storage 10% ·
Code quality/testing/presentation 5%.
