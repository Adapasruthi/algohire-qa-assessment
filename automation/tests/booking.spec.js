// API-level checks against Restful-booker (TC-23 invalid dates, TC-30 create/read agreement)
const { test, expect } = require('@playwright/test');

const API = process.env.API_URL || 'https://restful-booker.herokuapp.com';

const body = (over = {}) => ({
  firstname: 'QA', lastname: 'Tester', totalprice: 111, depositpaid: true,
  bookingdates: { checkin: '2026-12-20', checkout: '2026-12-25' },
  additionalneeds: 'Breakfast', ...over,
});

test('TC-30: created booking reads back with the same data', async ({ request }) => {
  const created = await request.post(`${API}/booking`, { data: body() });
  expect(created.status()).toBe(200);
  const { bookingid } = await created.json();

  const read = await request.get(`${API}/booking/${bookingid}`);
  expect(read.status()).toBe(200);
  const got = await read.json();
  expect(got.firstname).toBe('QA');
  expect(got.totalprice).toBe(111);
  expect(got.bookingdates).toEqual({ checkin: '2026-12-20', checkout: '2026-12-25' });
});

test('TC-23: checkout before checkin should be rejected', async ({ request }) => {
  const res = await request.post(`${API}/booking`, {
    data: body({ bookingdates: { checkin: '2026-12-25', checkout: '2026-12-20' } }),
  });
  // Expected by the business rule: a 4xx. If this fails, the API accepted invalid dates (see bug report).
  expect(res.status()).toBeGreaterThanOrEqual(400);
  expect(res.status()).toBeLessThan(500);
});
