-- Part 5: SQL data verification (PostgreSQL). "Now" = 2026-03-01 00:00.
-- Paste the CREATE/INSERT statements from the brief first, then run each query.
-- "Expected" outputs below are my hand-derived results: re-run each and paste the real output into evidence/sql/.
-- Assumption: 'Confirmed' (capital C) is a data defect, but is treated as confirmed in reporting queries via LOWER().

---------------------------------------------------------------
-- 1. REQUIRED QUERIES
---------------------------------------------------------------

-- Q1: Every room with its confirmed-booking count and total booked value (0 if none).
-- Condition sits in the LEFT JOIN's ON clause so rooms without bookings are kept.
SELECT r.id, r.room_number, r.room_type,
       COUNT(b.id)                 AS confirmed_bookings,
       COALESCE(SUM(b.totalprice),0) AS total_booked_value
FROM rooms r
LEFT JOIN bookings b ON b.room_id = r.id AND LOWER(b.status) = 'confirmed'
GROUP BY r.id, r.room_number, r.room_type
ORDER BY r.id;
-- Expected (id: count, value): 1: 2, 17500 | 2: 3, 28000 | 3: 1, 3800 | 4: 2, 40500 | 5: 0, 0 | 6: 1, 4000 | 7: 0, 0
-- (Room 2 = bookings 3, 7, 10; room 4 includes booking 8, whose status 'Confirmed' is counted via LOWER().)

-- Q2: Guests with more than one booking (GROUP BY + HAVING).
SELECT g.id, g.firstname, g.lastname, COUNT(b.id) AS bookings
FROM guests g
JOIN bookings b ON b.guest_id = g.id
GROUP BY g.id, g.firstname, g.lastname
HAVING COUNT(b.id) > 1
ORDER BY g.id;
-- Expected: guests 1 (2), 2 (2), 6 (2). Note guest 1 and 4 are the same person (see audit A3), so Rahul really has 3.

-- Q3: Rooms free for every night from 2026-03-12 to the morning of 2026-03-14 (nights of the 12th and 13th).
-- A booking occupies nights [checkin, checkout); checkout day is free. Overlap test: checkin < 14th AND checkout > 12th.
-- Cancelled bookings do not block the room.
SELECT r.id, r.room_number, r.room_type
FROM rooms r
WHERE NOT EXISTS (
  SELECT 1 FROM bookings b
  WHERE b.room_id = r.id
    AND LOWER(b.status) <> 'cancelled'
    AND b.checkin  < DATE '2026-03-14'
    AND b.checkout > DATE '2026-03-12')
ORDER BY r.id;
-- Expected: rooms 2, 3, 4, 5, 7. (Rooms 1 and 6 are busy. Room 5 has NULL price and room 7 price 0, so not safely sellable: see A2.)

-- Q4: Nights booked per room in March 2026 (non-cancelled), clipped to the month; invalid date ranges count as 0.
SELECT r.id, r.room_number,
       COALESCE(SUM(GREATEST(0,
         LEAST(b.checkout, DATE '2026-04-01') - GREATEST(b.checkin, DATE '2026-03-01'))),0) AS march_nights
FROM rooms r
LEFT JOIN bookings b ON b.room_id = r.id AND LOWER(b.status) <> 'cancelled'
GROUP BY r.id, r.room_number
ORDER BY r.id;
-- Expected: 1:7, 2:3, 3:0, 4:3, 5:0, 6:1, 7:0

---------------------------------------------------------------
-- 2. DATA AUDIT (each: problem | cause in the application | constraint that would prevent it)
---------------------------------------------------------------

-- A1: Duplicate room number. Rooms 1 and 6 are both '101'.
-- Cause: no uniqueness check on create/edit room. Fix: UNIQUE (room_number).
SELECT room_number, COUNT(*), ARRAY_AGG(id) FROM rooms GROUP BY room_number HAVING COUNT(*) > 1;

-- A2: Missing / zero price. Room 5 NULL, room 7 = 0.
-- Cause: price not validated in admin form/API. Fix: price_per_night INT NOT NULL CHECK (price_per_night > 0).
SELECT * FROM rooms WHERE price_per_night IS NULL OR price_per_night <= 0;

-- A3: Duplicate guest. Guests 1 and 4: same name/phone, email differs only by case.
-- Cause: email compared case-sensitively, no dedupe. Fix: UNIQUE index on LOWER(email).
SELECT LOWER(email), COUNT(*), ARRAY_AGG(id) FROM guests GROUP BY LOWER(email) HAVING COUNT(*) > 1;

-- A4: Invalid email (guest 5: missing '@') and missing phone (guest 3).
-- Cause: server-side validation missing, only client-side or none. Fix: CHECK (email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'); phone NOT NULL if required.
SELECT id, email, phone FROM guests WHERE email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' OR phone IS NULL;

-- A5: Impossible dates. Booking 3 checkout BEFORE checkin; booking 4 zero nights.
-- Cause: date order not validated on create/update. Fix: CHECK (checkout > checkin).
SELECT id, checkin, checkout FROM bookings WHERE checkout <= checkin;

-- A6: Orphan references. Booking 6 -> room 9 (missing); booking 7 -> guest 42 (missing); payment 7 -> booking 15; message 3 -> guest 99.
-- Cause: deletes without cascade/restrict, or inserts without existence check. Fix: FOREIGN KEY constraints.
SELECT 'booking->room' AS issue, b.id FROM bookings b LEFT JOIN rooms r ON r.id = b.room_id WHERE r.id IS NULL
UNION ALL SELECT 'booking->guest', b.id FROM bookings b LEFT JOIN guests g ON g.id = b.guest_id WHERE g.id IS NULL
UNION ALL SELECT 'payment->booking', p.id FROM payments p LEFT JOIN bookings b ON b.id = p.booking_id WHERE b.id IS NULL
UNION ALL SELECT 'message->guest', m.id FROM messages m LEFT JOIN guests g ON g.id = m.guest_id WHERE g.id IS NULL;

-- A7: Inconsistent status value. Booking 8 = 'Confirmed'.
-- Cause: free-text status written by a different code path. Fix: CHECK (status IN ('confirmed','cancelled')) or ENUM.
SELECT id, status FROM bookings WHERE status NOT IN ('confirmed','cancelled');

-- A8: totalprice does not equal nights x room price. Booking 3 (8000 vs -8000), 4 (3800 vs 0), 8 (21000 vs 19500).
-- Cause: price computed client-side or trusted from request. Fix: compute server-side; CHECK/trigger on totalprice.
SELECT b.id, b.totalprice, (b.checkout - b.checkin) * r.price_per_night AS expected
FROM bookings b JOIN rooms r ON r.id = b.room_id
WHERE b.totalprice <> (b.checkout - b.checkin) * r.price_per_night;

-- A9: Double booking. Bookings 1 and 2 (room 1) overlap 12-14 March, both confirmed.
-- Cause: availability check missing or race condition. Fix: EXCLUDE USING gist (room_id WITH =, daterange(checkin,checkout) WITH &&) WHERE (status <> 'cancelled').
SELECT a.id AS booking_a, b.id AS booking_b, a.room_id
FROM bookings a JOIN bookings b ON a.room_id = b.room_id AND a.id < b.id
WHERE LOWER(a.status) <> 'cancelled' AND LOWER(b.status) <> 'cancelled'
  AND a.checkin < b.checkout AND b.checkin < a.checkout;

-- NOTE on A9 prevention: adding the exclusion constraint to the existing bookings table FAILS here with
-- "range lower bound must be less than or equal to range upper bound", because booking 3 has checkout < checkin (A5).
-- That error is itself proof of the A5 data problem. Demonstrate the constraint on a clean table instead:
--   CREATE EXTENSION IF NOT EXISTS btree_gist;
--   CREATE TABLE bookings_clean (id INT PRIMARY KEY, room_id INT, checkin DATE, checkout DATE, status TEXT,
--     CHECK (checkout > checkin),
--     EXCLUDE USING gist (room_id WITH =, daterange(checkin, checkout) WITH &&) WHERE (status <> 'cancelled'));
--   INSERT INTO bookings_clean VALUES (1,1,'2026-03-10','2026-03-14','confirmed');
--   INSERT INTO bookings_clean VALUES (2,1,'2026-03-12','2026-03-15','confirmed');  -- rejected: overlaps booking 1

-- A10: Duplicate payment. Payments 2 and 3 are identical (booking 2, 7500, same minute): customer charged twice.
-- Cause: double submit / retry without idempotency key. Fix: UNIQUE (booking_id, kind, idempotency_key).
SELECT booking_id, amount, kind, status, paid_at, COUNT(*)
FROM payments GROUP BY booking_id, amount, kind, status, paid_at HAVING COUNT(*) > 1;

-- A11: Payments disagree with bookings. Overpaid: bookings 2 (15000 vs 7500) and 8 (25000 vs 21000).
--      depositpaid = TRUE with no captured payment: bookings 7 and 11 (payment failed).
-- Cause: flag set before payment confirmation; no reconciliation. Fix: derive depositpaid from payments; CHECK/trigger on sum.
WITH paid AS (
  SELECT b.id, b.totalprice, b.depositpaid,
         COALESCE(SUM(p.amount) FILTER (WHERE p.kind='charge' AND p.status='captured'),0) AS captured
  FROM bookings b LEFT JOIN payments p ON p.booking_id = b.id
  GROUP BY b.id, b.totalprice, b.depositpaid)
SELECT * FROM paid WHERE captured > totalprice OR (depositpaid AND captured = 0);

-- A12: Cancelled booking 9 still has captured payment 7600 and no refund row.
-- Cause: cancel flow does not trigger refund. Fix: refund workflow + check cancelled bookings have net payment 0 or a refund row.
SELECT b.id, p.amount, p.status FROM bookings b JOIN payments p ON p.booking_id = b.id
WHERE b.status = 'cancelled' AND p.status = 'captured'
  AND NOT EXISTS (SELECT 1 FROM payments r WHERE r.booking_id = b.id AND r.kind = 'refund');

-- A13: Timeline impossibilities. Payment 9 paid 08:40, before booking 6 was created 08:45;
--      booking 5 created 20 Feb for a stay starting 10 Feb; booking 9 created 22 Feb before guest 8 existed (25 Feb).
-- Cause: client-supplied timestamps or backfilled data. Fix: server-side DEFAULT now(); CHECK (created_at::date <= checkin).
SELECT 'payment before booking' AS issue, p.id FROM payments p JOIN bookings b ON b.id = p.booking_id WHERE p.paid_at < b.created_at
UNION ALL SELECT 'booking created after checkin', id FROM bookings WHERE created_at::date > checkin
UNION ALL SELECT 'booking before guest', b.id FROM bookings b JOIN guests g ON g.id = b.guest_id WHERE b.created_at::date < g.created_at;

-- A14 (operational): unread messages older than 7 days at "now" (message 2 "Parking"). Message 3 is unread but only 6 days old, so it is not listed; it is an orphan (A6).
SELECT id, subject, created_at FROM messages WHERE NOT is_read AND created_at < TIMESTAMP '2026-03-01' - INTERVAL '7 days';

---------------------------------------------------------------
-- 3. FROM DATA TO API  -> YOU must do this live against restful-booker.herokuapp.com
---------------------------------------------------------------
-- Suggested: A5 (POST /booking with checkout before checkin) and A8 (totalprice inconsistent with dates).
-- Record the request, response and date/time. I deliberately don't pre-write results.

---------------------------------------------------------------
-- 4. BUG REPORT (draft: confirm with your own query output)
---------------------------------------------------------------
-- Title: Customer charged twice for the same booking (duplicate captured payment)
-- Kind: Data problem | Severity: Critical | Priority: P0 (money taken from guests; refunds, trust, legal exposure)
-- Evidence query: see A10. Output: booking_id 2, amount 7500, captured, 2026-02-03 11:31, count 2.
-- Expected: one charge per booking (booking 2 totalprice = 7500). Actual: 15000 captured.
-- Likely cause: double-submit/retry without idempotency. Prevention: unique idempotency key per charge.
