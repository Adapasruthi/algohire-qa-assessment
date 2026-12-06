// TC-15 Admin logs in with valid credentials, TC-26 Admin login with wrong password
const { test, expect } = require('@playwright/test');

const USER = process.env.ADMIN_USER;
const PASS = process.env.ADMIN_PASS;

test.describe('Admin login', () => {
  test('TC-15: valid credentials open the admin area', async ({ page }) => {
    test.skip(!USER || !PASS, 'Set ADMIN_USER and ADMIN_PASS environment variables');
    await page.goto('/admin');
    await page.locator('#username').fill(USER);
    await page.locator('#password').fill(PASS);
    await page.locator('#doLogin').click();

    // Logged-in state: login form is gone and a logout control is available.
    await expect(page.locator('#username')).toHaveCount(0);
    await expect(page.getByText('Logout')).toBeVisible();
  });

  test('TC-26: wrong password is rejected and admin stays locked', async ({ page }) => {
    test.skip(!USER, 'Set ADMIN_USER environment variable');
    await page.goto('/admin');
    await page.locator('#username').fill(USER);
    await page.locator('#password').fill('definitely-wrong-password');
    await page.locator('#doLogin').click();

    // Still on the login form, and no logout control means no session was created.
    await expect(page.locator('#doLogin')).toBeVisible();
    await expect(page.getByText('Logout')).toHaveCount(0);
  });
});
