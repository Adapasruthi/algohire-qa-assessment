// TC-06 Submitting an empty booking form shows errors and creates no booking
const { test, expect } = require('@playwright/test');

test('TC-06: empty booking form is rejected with visible errors', async ({ page }) => {
  await page.goto('/reservation/1');

  const reserve = page.getByRole('button', { name: 'Reserve Now' });
  await reserve.click();                       // opens the form if it is collapsed
  if (await page.locator('input[name="firstname"]').count() === 0) {
    throw new Error('Booking form fields not found: re-check locators with `npx playwright codegen`');
  }
  await reserve.click();                       // submit with every field empty

  // An error message must appear and no confirmation may be shown.
  await expect(page.getByText(/must not be empty|should not be blank|must be/i).first()).toBeVisible();
  await expect(page.getByText(/booking confirmed/i)).toHaveCount(0);
});
