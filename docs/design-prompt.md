# Prompt for Claude Design: redesign 5rooga

Copy everything below the line into Claude Design.

---

Design a complete mobile app UI for **5rooga** (from the Egyptian word *khrooga*, "an outing"). It is a Flutter app for Android and iOS. Friends in Egypt (ages 18–35) plan an outing together, vote on the place, pre-order from the venue's menu, and the bill splits itself exactly. Venues (restaurants, cafés, padel courts, bowling alleys, escape rooms) accept bookings and confirm payments in the same app.

I'm redesigning from scratch because the current design feels generic. I want something with a real point of view, made for this audience and this city, not a template.

## The feeling

- **Social and warm, but trustworthy with money.** It's a night out with friends, and it also tells people exactly what they owe. Fun on the planning screens, calm and precise on the bill.
- **Rooted in Cairo, without clichés.** Take cues from real things: printed restaurant receipts and their monospaced totals, cinema and match tickets, café menus on the wall, hand-painted shop signs, the warm light of a rooftop at night. No pyramids, camels, lotus flowers or "Egyptian" ornament.
- **Each friend is a person, not a row.** Every member has their own colour, used on their avatar, their slice of the bill and their votes, so you can follow one person across screens.

## Make it not look AI-designed

Avoid all of these:
- purple-to-blue gradients, mesh or blob backgrounds, glassmorphism and frosted cards
- a sparkle ✨ icon or a rainbow glow to mean "AI"
- every screen being the same white rounded card on grey, with 24 px radius on everything
- generic 3D illustrations, smiling-people stock art, emoji used as icons
- huge empty hero areas, centred everything, and "Welcome back! 👋" headers
- Inter or SF everywhere with no type personality
- shadows on every card, pill buttons for every action, and ten accent colours

Do instead:
- **A clear type hierarchy with character.** Choose any fonts you like that give the app a personality and stay very readable. Use tabular figures (or a monospaced face) for amounts and dates, so totals line up like a receipt.
- **One signature visual idea, used with restraint.** For example, bills and invites cut like tickets with a perforated edge, or totals printed like a receipt. Use it on 3 or 4 key moments, not everywhere.
- **A limited palette:** one strong brand colour, one accent for points and rewards, neutrals with some warmth, three person colours, and success, warning and error colours. Light, dark or both is your call: pick whatever makes the concept strongest.
- **Density where it helps:** the bill and the venue's bookings should show a lot at a glance, like a well-set receipt or a kitchen ticket, not one fact per card.
- **Real content in every mock-up** (below), never lorem ipsum.

## Hard rules

- **Implementation:** it must be buildable with Flutter Material 3 widgets and a theme (ColorScheme, TextTheme, a few custom widgets). No custom-painted illustrations as core UI, no heavy animation.
- **Accessibility:** text contrast meets WCAG AA (4.5:1), touch targets are at least 48 × 48 dp, and status is never shown by colour alone (always with a text label such as "Paid", "Cash pending" or "Birthday"). Icon-only buttons need a label.
- **Money:** always written like "780 EGP" (number, space, EGP), "2,333 EGP" with a thousands comma, and "−400 EGP" for discounts. Use whole pounds on screen.
- **Language:** English for now, with every layout ready for Arabic right-to-left. No text baked into images.
- **Names:** use invented venue names only. No real brands or logos.

## Users

- **Members:** friends. One member organizes each outing (invites, closes the vote, sends the booking, closes the bill).
- **Venue managers:** one account per venue, created by the admin. They manage bookings, the menu and venue settings.

## How an outing works (the core flow)

1. The organizer creates an outing and invites friends by username.
2. Friends vote on candidate places. AI can suggest places from a sentence like "something active and cheap near Zamalek".
3. Everyone pre-orders from the venue's menu: their own dishes plus dishes shared with the table.
4. The organizer sends the booking request. The venue accepts or rejects it with a reason, and requests outside working hours are rejected automatically.
5. Depending on the venue's policy, each person then pays nothing (pay at the venue), a deposit, or their full share before the outing is "Booked". The venue gets each guest's mobile number to call on the day.
6. At the table, the venue marks dishes "Served", live on every phone, and people can order extras.
7. The organizer closes the bill. It splits exactly: own items, plus an equal part of shared dishes, plus a share of service (12%) and VAT (14%) in proportion, minus the deposit already paid. Exceptions such as "Omar's birthday, he pays 0" can be typed in a sentence and read by AI. Shares are rounded to whole pounds and always add up to the exact total.
8. Each person chooses how to pay: card (online checkout), InstaPay (the venue confirms), or cash at the venue (the venue confirms). Card payments earn points: 1 point per 10 EGP, and 100 points give 10 EGP off.
9. When everyone has paid, the outing is "Settled".

Outing statuses (each needs a chip with text): Voting, Ordering, Deposits, Waiting (for the venue), Not accepted, Booked, Bill open, Settled, Cancelled. Payment statuses: Not paid, Cash pending, InstaPay pending, Paid by card, Paid in cash, Paid by InstaPay, Birthday or exception (pays 0).

## Screens to design

For each screen, show the normal state, plus loading, empty and error (with Retry) where they apply.

**Accounts**
1. Sign in: email, password with show or hide, "Forgot password?", Sign in, and "Don't have an account? Create new account".
2. Sign up: name, username with a live "Available" or "Taken" check, email, password, confirm password, and "Already have an account? Sign in".
3. Complete your profile, shown after sign-up: a required Egyptian mobile number (01xxxxxxxxx), plus an optional photo (camera or gallery), favourite places and dietary notes.

**Member tabs:** Home, Explore, Outings, Profile, plus a bell for Notifications on Home.

4. Home: a greeting, the points card (balance and progress to the next 10 EGP), New outing, invites with Join or Decline, upcoming outings with status, and things you still need to do (vote, order, pay).
5. Explore: search, type filters (Restaurant, Café, Padel, Bowling, Escape room), "Near me" by GPS with distance, and venue cards showing the payment policy ("Pay at the venue", "100 EGP deposit", "Pay in full before"), whether the venue is open now, and the average price. It works offline from a cache, with a small "offline" note.
6. Venue details: cover photo, area, hours, payment policy, menu preview, and "Plan an outing here".
7. Outings tab: your outings grouped by Active and Past, with status.
8. New outing: name, date and time (12-hour), invite friends, "Where?" with candidate places, and a "Suggest places" button.
9. Suggest places (AI sheet): the member describes what the group wants, and the sheet shows up to 3 venues, each with a one-line reason. Buttons: "Add to places", and "Pick places yourself" as the fallback. Make the AI feel like a helpful friend, not magic: no sparkles.
10. Outing details: a step tracker (Vote, Order, Deposits, Booked, Bill), the venue, time and status, members with their colours and statuses, the action card for your current step, the venue's reject reason if any, and organizer-only actions (Edit outing, Close vote, Send booking, Close the bill, Cancel).
11. Vote: candidate places with votes per friend, shown with avatars in their colours.
12. Menu: section chips, dish rows with a photo, description, price and labels (spicy, vegetarian), "Sold out", Add, a stepper, and an option to add a dish for yourself or share it with the table. A dish sheet. An order bar with "Your part ≈ 120 EGP" and Review.
13. Order review: your own and your shared dishes, an estimate, and Confirm.
14. Deposit or full prepayment: the amount due, "How do you want to pay?" (only Card and InstaPay at this step), and the status of each friend's payment.
15. Live table (booked outing): what each person ordered, "Served" marks updating live, and ordering extras.
16. Bill: every cost line (subtotal, service 12%, VAT 14%, deposits paid), the big "Left to pay" total, a split bar with one slice per friend in their colour (people paying 0 left out), each person's share with a text status, and "How it splits" (a sheet explaining one person's share line by line).
17. "Who pays 0?" exceptions sheet: the organizer types "It's Omar's birthday, he doesn't pay" and AI proposes "Omar pays 0 · Birthday" with Apply. Anything it can't apply is listed as "Not applied", with a manual list of people underneath as the fallback.
18. Pay panel and "How do you want to pay?": your share, use points (in blocks of 100, shown as the discount), then Card, InstaPay (shows the venue's InstaPay address and "Yes, I sent it") or Cash at the venue. Then the confirmation and success screens, with points earned.
19. Notifications: updates with a "New" label, "Mark all as read", and tapping one opens the right screen.
20. Profile: photo, name, @username, member since, the points card, and sections for Account (Edit profile, Change password), Friends (with a requests badge), Rewards, About and Sign out.
21. Edit profile and Change password.
22. Friends: incoming requests with Accept or Decline, a friends list with remove or block, and "Add a friend" with search by part of a name or username.
23. Rewards: points balance, history (earned and used), and how points work.

**Venue manager tabs:** Bookings, Menu, Venue, plus a bell.

24. Bookings: cards for each group showing name, date, people, status chip, "3 of 5 ordered", "2 of 5 deposits paid", and "2 cash payments to confirm". New requests stand out.
25. Booking details: summary; for a new request, Accept (with an optional table label) or Reject with a reason the group sees; guests' mobiles with Call (only after accepting); the kitchen order with "Served"; deposits and payments with "Confirm cash" and "Confirm InstaPay" ("Yes, received" or "Not received"); and "Everyone has paid. Settled."
26. Menu editor: sections, dishes with photo, price and "Available today", and reorder.
27. Dish editor: photo from camera or gallery, name, price (whole EGP), section, description, labels, Available today, and Remove dish.
28. Venue settings: a "Your account" card at the top, venue name, area, cover photo, location ("Use my location"), working hours per day (12-hour), "Payment before the booking" (At the venue, Deposit or Full) with the deposit amount, the InstaPay address, and Sign out.

## Content to use in the mock-ups

- **People:** Youssef (the current user, shown as "You"), Sara, Omar, Ali, Mariam.
- **Venues:** Café Nile (Zamalek), Sakia Rooftop, Strike Alley Maadi, Zamalek Smash Padel, The Locked Room (Heliopolis), Puzzle Box.
- **Outings:** "Friday dinner" at Café Nile, Thu 12 Nov, 8:00 PM; "Padel doubles", Sun 15 Nov, 9:00 PM; "Bowling night", Sat, 6:00 PM (an invite from Mariam).
- **Reference bill:**
  - Subtotal 2,140 EGP · Service 12% 257 EGP · VAT 14% 336 EGP · Deposits paid −400 EGP · Left to pay 2,333 EGP.
  - Shares: You 780 (Not paid), Sara 645 (Cash pending), Omar 0 (Birthday), Ali 908 (Paid by card).
  - You pay by card with 200 points: −20 EGP, so you pay 760 EGP and earn 76 points.
- **Points:** a balance of 240.

## What to deliver

1. **The design system:** colour tokens for the theme or themes you chose, the type scale (UI and amounts), spacing, radius, elevation (or the lack of it), and icon style.
2. **Core components:** buttons, inputs, chips (status and filter), the ticket or receipt card, the split bar, the person avatar, the amount text, the step tracker, list rows, sheets, the bottom navigation, and the empty, loading and error blocks.
3. **Every screen above,** at phone size (360–412 dp wide), in the main state, plus the key empty, loading and error states.
4. **A short rationale** (half a page): the concept, why it fits Cairo friends going out, and how it keeps money screens trustworthy.
