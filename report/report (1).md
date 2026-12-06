# Algohire QA Engineer Assessment: Report

**Candidate:** Shruthi Adapa | **Date tested:** 5 Dec 2026, 11:05 PM to 6 Dec 2026, 5:36 PM IST (overall window; per-session times below)
**Environment:** Windows 11, Google Chrome 158.0.8127.108, desktop. Sites: https://automationintesting.online (public and /admin), https://restful-booker.herokuapp.com (API), PostgreSQL 19 on dbfiddle.uk. The hosted sites were used, not a local install.
**Evidence naming:** `evidence/<area>/<ID>.png` matches the bug (BUG-nn), session (S1–S3), API (S4) and SQL (S5) IDs below.

> **DRAFT NOTE (delete before submitting):** sections marked DRAFT contain two possible outcomes. Run the test, keep the true one, delete the other. Check with: `grep -n DRAFT report/report.md` (must print nothing).

---

## Part 1: Product understanding

**Product.** A bed-and-breakfast website with a public booking and contact flow, and an admin area (`/admin`) where the owner manages rooms, bookings and messages. The website talks to an API that stores data in a database.

**Users and goals**

| User | Main goals |
|---|---|
| Guest | See rooms and prices, pick dates, book, get confirmation. |
| Owner / admin | Log in securely, manage rooms and prices, see and edit bookings, read and answer messages, keep availability correct. |
| Enquirer | Find contact details and send a message without booking. |
| Support staff (assumed) | Look up bookings and messages to resolve guest issues. |

**Core flows.** Browse rooms (home, room card, details). Book (room, dates, guest details, submit, confirmation). Contact the owner (form, submit, success, message appears in admin). Admin: login, then rooms (create, edit, delete), bookings (view, edit, cancel), messages (read, mark, delete), logout.

```
Guest:   Home -> Rooms -> Pick room -> Dates -> Details -> Submit -> Confirmation / Error
Contact: Home -> Contact form -> Submit -> Success -> Admin Messages
Admin:   Login -> Rooms | Bookings | Messages -> Logout
```

**Top 5 risks (ranked)**
1. Double booking or wrong availability: the core promise; overbooked guests, refunds, lost trust.
2. Wrong price or dates saved: revenue loss and bad data in every report.
3. Booking silently fails or is lost: guest arrives with no room, or owner holds a room for no one.
4. Admin access control or session weakness: exposes guest personal data and lets someone change rooms and prices.
5. Weak validation of guest details: unreachable guests, broken screens, mishandled personal data.

**Assumptions.** Prices are per night in one currency and checkout day is free; no online payment; one admin account; guest details are personal data; the site resets so persistence is not guaranteed; the website and API should enforce the same rules.

**Questions for the product owner.** (1) Min/max stay, how far ahead, same-day turnover? (2) Is a room blocked immediately on booking, and how are simultaneous bookings handled? (3) Who sets price, how is it validated? (4) What happens to bookings when a room is edited or deleted? (5) Is payment planned, and what sets "deposit paid"? (6) Reply time for messages, any guest emails? (7) Rules for guest data retention and access? (8) Supported browsers, accessibility needs? (9) Admin roles, lockout, session timeout? (10) What blocks a release?

---

## Part 2: Exploratory testing

Three sessions of 45–60 minutes each within the testing window above. [DRAFT: write each session's own start and end time, e.g. S1 11:05 PM–12:00 AM.]

### Session 1: Public site, booking and contact
- **Charter:** Explore booking and contact with varied dates and inputs to find validation gaps and confusing feedback.
- **Heuristic:** Boundary and input-variation thinking; Money tour.
- **What I tried:** [edit] Empty and invalid fields, special characters, past dates, checkout before check-in, date entry on home page versus reservation page, contact form.
- **What I saw / surprised me:** Names accept `<script>` text and the booking still confirms (BUG-01). Date format differs between home (DD/MM/YYYY) and reservation/confirmation (YYYY-MM-DD) (BUG-02). Home availability form accepts a past check-in (BUG-03) and checkout earlier than check-in (BUG-04). A "Single Room" is labelled "Max 2 Guests" (BUG-05). The confirmation shows dates only, with no guest name or booking reference (BUG-06).
- **Questions raised:** Should past dates be bookable? Is a booking reference intended? What is the intended max guests for a single room?
- **Covered / skipped:** Covered booking form validation, dates and contact form. Skipped payment (none exists), email delivery, multi-browser testing.

### Session 2: Admin area
- **Charter:** Explore admin for state-change problems and public/admin sync issues.
- **Heuristic:** State-based thinking; Back-alley tour.
- **What I tried:** [edit] Login, editing a booking in a room, price field, messages (blank subject, long text), far-future dates.
- **What I saw / surprised me:** Admin booking edit allows a manual price but the saved price is recalculated (BUG-07). Blank message subjects are accepted (BUG-08). No max length on name fields (BUG-09). Dates years ahead (e.g., 2033) are accepted (BUG-10). The message list has no pagination (BUG-11).
- **Questions raised:** Is the price meant to be editable? What is the longest stay or furthest date allowed?
- **Covered / skipped:** Covered bookings and messages. Skipped branding settings and report pages, which are outside the booking risks.

### Session 3: Browser DevTools, screen versus API
- **Charter:** Compare what the screen shows with the API payloads and errors.
- **Heuristic:** SFDIPOT (Data and Interfaces).
- **What I tried:** [edit] Network tab with Fetch/XHR filter; empty booking form; compared response messages with the UI.
- **What I saw / surprised me:** The API returns a list of validation messages, and the UI prints them in one pink box that is not tied to individual fields (BUG-12). Some messages expose backend rules such as "size must be between 11 and 21" (BUG-13).
- **Questions raised:** Does the UI validate before sending, or does it rely on the server?
- **Covered / skipped:** Covered booking and message requests. Skipped load and security testing as the rules forbid it.

---

## Part 4: API testing (written findings)

**Collection.** `api/collection.json`: 34 requests in five folders (chained flow, authentication, negative and edge, other positive, website versus API). Credentials come from a Postman environment; tokens are not stored in the file.

**Chained flow.** Get token, create booking, read back, update (PUT), partial update (PATCH), delete, confirm 404. Variables `token` and `bookingId` pass between requests. Assertions cover status code, response body, `Content-Type` header and response time under 2 seconds. Evidence: `evidence/api/S4-chain.png`.

**Authentication.** The API accepts a token sent as `Cookie: token=<token>` (obtained from `POST /auth`) or `Authorization: Basic <base64(username:password)>` on update and delete endpoints. **DRAFT, VERIFY BEFORE SUBMITTING: for every row keep ONE option (or write the real result) and delete the rest and this note.**

| Case (request) | Option A | Option B | Real result (fill in) |
|---|---|---|---|
| Valid credentials, `POST /auth` (A1) | 200, body has a `token` | 200, body has `token` but different field name | |
| Wrong password, `POST /auth` (A2) | 200 with body `{"reason":"Bad credentials"}` and no token | 401 or 403 with no token | |
| Missing body, `POST /auth` (A3) | 200 with a "Bad credentials" reason | 400 or 500 error | |
| Basic header on `PUT` (A4) | 200, booking updated | 401/403, Basic not accepted | |
| No credentials on `PUT` (A5) | 403 Forbidden | 401 Unauthorized | |
| Invalid token on `PUT` (A6) | 403 Forbidden | 401 Unauthorized | |
| No credentials on `DELETE` (A7) | 403 Forbidden | 401 Unauthorized | |
| Token sent on public `POST /booking` (A8) | 200, token ignored | 4xx, token rejected | |

**How each claim was checked:** by sending the matching request in `api/collection.json` folder 02 and saving the response as `evidence/api/A1.png` … `A8.png`. [DRAFT: delete this line if you did not run them.]

**Differences between the API and its documentation** (request and response evidence in `evidence/api/`):
1. `/ping`: the documentation says 201 Created, the API returns 200 (BUG-14).
2. DeleteBooking: the heading says "Success 200" but the text says 201 Created; the live response is 201 (BUG-15).
3. PartialUpdateBooking is documented as PATCH but its curl example uses PUT (BUG-16).
4. Request-body tables omit the `bookingdates` object wrapper (BUG-17).
5. The Basic auth default value is malformed with a stray bracket (BUG-18).
6. The DELETE `id` parameter is described as "update" (BUG-19).

**Website versus API.** **DRAFT, VERIFY BEFORE SUBMITTING: keep one option and delete the other and this note.**

Action in browser: made a booking on the site with DevTools open and copied the request (Network, Fetch/XHR, Copy as cURL) with made-up data. Replayed it in Postman folder 05, then changed `checkout` to a date before `checkin`.

- **Option A:** the website blocks reversed dates in the form (or shows an error), but the API accepted the replayed request with a 2xx response and created the booking. The API does not enforce a rule the UI does.
- **Option B:** the API also rejected it with a 4xx response, so the rule is enforced in both places.

Evidence: `evidence/api/W1.png` (original replay), `W2.png` (varied request).

---

## Part 5: SQL (summary; full detail in `sql/queries.sql`)

Four required queries and fourteen audit queries were run on PostgreSQL 19. The audit found duplicate room numbers, missing or zero prices, a duplicate guest, invalid email, impossible dates, orphan references in four tables, inconsistent status text, price mismatches, a double booking, a duplicate payment, overpayment and failed deposits, an unrefunded cancelled booking and timeline impossibilities. Part 5.3 (does the Restful-booker API allow the same bad data) — **DRAFT, VERIFY: keep one option per problem, delete the rest and this note.**
- *Problem A5, checkout before check-in.* Request: `POST /booking` with `checkin 2026-12-25`, `checkout 2026-12-20`. **Option A:** 200 and a `bookingid` returned (API allows the problem). **Option B:** 4xx or 500 (API prevents it).
- *Problem A8, negative or mismatched `totalprice`.* Request: `POST /booking` with `totalprice -500`. **Option A:** 200 and the booking stores -500 (API allows it). **Option B:** 4xx or 500 (API prevents it).
Evidence: `evidence/sql/53-reversed-dates.png`, `53-negative-price.png`. Adding an exclusion constraint to the existing table failed with "range lower bound must be less than or equal to range upper bound": this is caused by booking 3 (checkout before check-in) and confirms that problem. Evidence: `evidence/sql/`.

---

## Part 6: Bug reports

Kinds: Functional, UX, Data, Documentation. Environment for UI bugs: Windows, Chrome, desktop, 5 Dec 2026 [time IST]. Sources of expectation are stated per bug.

### BUG-01 [Functional / validation] Name field accepts `<script>` text and the booking confirms
- **Steps:** 1. Open `https://automationintesting.online/reservation/1`. 2. Enter `<script>alert(1)</script>` in Firstname. 3. Fill other fields with made-up data. 4. Click Reserve Now.
- **Actual:** Booking is confirmed with the text stored as entered. **Expected:** Input is rejected or safely escaped everywhere it is displayed (OWASP input handling guidance), including admin. [Confirm in admin whether it renders as text or HTML before claiming XSS.]
- **Severity:** Medium, **Priority:** Medium. It is a potential stored XSS vector in the admin view, but exploitation needs an admin to open it.
- **Evidence:** `evidence/exploratory/S1-02.png`, `S1-03.png`.

### BUG-07 [UX, non-obvious: admin state change] Admin can edit a booking price but the backend overrides it
- **Steps:** 1. Log in to `/admin`. 2. Open Room 101 and edit an existing booking. 3. Change Price from 400 to 100. 4. Save.
- **Actual:** The price reverts to an auto-calculated value (700). **Expected:** The field is read-only if the price is always calculated, or the manual value is saved if overrides are allowed (the UI offers an editable field, so it implies the edit works).
- **Severity:** Low, **Priority:** Low. No data loss, but admins are misled about what was saved.
- **Evidence:** `evidence/exploratory/S2-02.png`, `S2-03.png`.

### BUG-08 [Functional / validation] Contact messages are accepted with a blank subject
- **Steps:** 1. Open the Contact form. 2. Leave Subject empty and fill the rest. 3. Submit. 4. Open Admin, Messages.
- **Actual:** Message is saved and listed with an empty subject. **Expected:** Subject is required or a default is used, so messages can be triaged.
- **Severity:** Low, **Priority:** Low. Reduces admin efficiency but nothing breaks.
- **Evidence:** `evidence/exploratory/S2-05.png`.

### BUG-12 [UX, non-obvious: website and API disagree on presentation] Raw API validation errors appear in one box
- **Steps:** 1. Open `https://automationintesting.online/reservation/3`. 2. Leave all fields empty. 3. Click Reserve Now (watch DevTools, Network).
- **Actual:** The 400 response messages ("must not be empty", "size must be between 11 and 21", "Firstname should not be blank") are shown together in a pink box, not mapped to fields. **Expected:** Errors appear beside the relevant fields in user-friendly wording.
- **Severity:** Medium, **Priority:** Medium. It hurts completion of the key flow and exposes backend rules.
- **Evidence:** `evidence/exploratory/S3-02.png`.

### BUG-16 [Documentation mismatch, API] PartialUpdateBooking is PATCH but its example uses PUT
- **Steps:** 1. Open `https://restful-booker.herokuapp.com/apidoc/index.html`. 2. Go to Booking, PartialUpdateBooking. 3. Compare the method label with the curl example.
- **Actual:** Method shows PATCH, the example uses `-X PUT`. **Expected:** Example matches the documented method. A PUT replaces the booking rather than patching it.
- **Severity:** Medium, **Priority:** Medium. A developer copying the example may overwrite data. [Add a request/response from Postman showing PATCH and PUT behave differently.]
- **Evidence:** `evidence/api/S4-02.png`.

### BUG-17 [Documentation mismatch, API] Request-body tables omit the `bookingdates` wrapper
- **Steps:** 1. Open the API docs. 2. Read the request body tables for CreateBooking, UpdateBooking and PartialUpdateBooking.
- **Actual:** `checkin` and `checkout` appear as top-level fields, though the JSON example nests them under `bookingdates`. **Expected:** The table shows `bookingdates` as an object containing both fields.
- **Severity:** Medium, **Priority:** Medium. Sending flat dates gives wrong or missing data. [Prove it: send flat dates in Postman and attach the response.]
- **Evidence:** `evidence/api/S4-03.png`.

### BUG-20 [Data] Nothing prevents two confirmed bookings for the same room and overlapping dates
- **Steps:** Run on the provided dataset (PostgreSQL 19, dbfiddle.uk):
  ```sql
  SELECT a.id AS booking_a, b.id AS booking_b, a.room_id
  FROM bookings a JOIN bookings b ON a.room_id = b.room_id AND a.id < b.id
  WHERE LOWER(a.status) <> 'cancelled' AND LOWER(b.status) <> 'cancelled'
    AND a.checkin < b.checkout AND b.checkin < a.checkout;
  ```
- **Actual:** Returns bookings 1 and 2 for room 1 (10–14 Mar and 12–15 Mar). **Expected:** The database rejects overlapping bookings for one room (exclusion constraint on `daterange(checkin, checkout)`), because a double booking is the top business risk.
- **Severity:** High, **Priority:** High. Overbooked guests, refunds and reputational damage.
- **Evidence:** `evidence/sql/S5-04.png`.

### BUG-21 [Data] Bookings reference rooms and guests that do not exist
- **Steps:** Run the orphan query in `sql/queries.sql` (audit A6).
- **Actual:** Booking 6 points to missing room 9 and booking 7 to missing guest 42 (also payment 7 to booking 15 and message 3 to guest 99). **Expected:** Foreign keys reject such rows.
- **Severity:** High, **Priority:** High. Reports and screens that join these tables lose or misstate bookings and money.
- **Evidence:** `evidence/sql/S5-05.png`.

**Distribution check:** 2 non-obvious (BUG-07, BUG-12), 2 API (BUG-16, BUG-17), 2 data (BUG-20, BUG-21). Other issues found are listed in `evidence/bugs/other-findings.md`.

---

## Part 7: Test strategy and improvements

**Test pyramid and split.** Roughly 60% unit (price calculation, date overlap and order, input sanitisation: fast and exact where the worst bugs live), 30% API (chained create/read/update/delete, auth boundaries, validation: stable and cheap against the shared environment), 8% UI end-to-end (booking and admin login only: slowest and flakiest), plus time-boxed manual exploratory testing for usability, layout and surprises that scripts do not find.

**Smoke suite (every deploy, under 5 minutes).** Home loads with rooms; book a room with valid data; booking appears in admin; admin login works and wrong password fails; API ping and token.

**Regression suite (every release).** Smoke plus: date rules (reversed, same-day, past), double booking, availability after cancel, room create/edit/delete reflected on the public site, contact form and messages, API chained flow and negative cases, UI/API data agreement.

**Release checklist.** Smoke and regression green; no open P0/P1; DB constraints and migrations reviewed; overlap and orphan queries return zero rows; error messages reviewed; mobile width checked; admin access verified logged out; rollback plan; release notes.

**Test data and flaky tests in a shared, resetting environment.** Each test creates its own rooms and bookings with unique made-up names and future dates, never relies on fixed ids, and cleans up. Chain tests so they run in one pass. Retry a UI test once, wait on elements and network rather than sleeping, quarantine tests that fail intermittently and track them, and run against a local copy when the shared site is slow or reset.

**First 3 quality measures**
1. Double-booking count (target 0): it is the top risk.
2. Defect escape rate (bugs found after release versus before): shows whether testing is catching the right things.
3. Data-integrity query failures per release (orphans, bad dates, duplicates): turns the audit into a repeatable check.

**5 improvements (prioritised)**

| # | Problem | Change | Effort | Value |
|---|---|---|---|---|
| 1 | Overlapping bookings possible | Exclusion constraint plus availability check in the API | Low | High |
| 2 | Invalid dates and prices accepted | Server-side validation and DB CHECK constraints | Low | High |
| 3 | Orphans and duplicates in data | Foreign keys, unique room numbers and emails | Low | High |
| 4 | Raw validation errors, unclear UX | Map API errors to fields with friendly text | Medium | High |
| 5 | Few automated checks | Run the Postman/Newman chain and a small Playwright smoke suite in CI | Medium | High |
