const { test, expect } = require('@playwright/test');

test('Swag Labs Login Suite', async ({ page }) => {
  // 1. Positive: Valid login
  await page.goto('https://www.saucedemo.com');
  await page.locator('[data-test="username"]').fill('standard_user');
  await page.locator('[data-test="password"]').fill('secret_sauce');
  await page.locator('[data-test="login-button"]').click();
  await expect(page).toHaveURL('https://www.saucedemo.com/inventory.html');

  // Logout or navigate back for next test
  await page.goto('https://www.saucedemo.com');

  // 2. Negative: Invalid login
  await page.locator('[data-test="username"]').fill('standard_user');
  await page.locator('[data-test="password"]').fill('wrong_password');
  await page.locator('[data-test="login-button"]').click();
  const errorMessage1 = page.locator('[data-test="error"]');
  await expect(errorMessage1).toBeVisible();
  await expect(errorMessage1).toContainText('Epic sadface: Username and password do not match any user in this service');

  // 3. Boundary: Empty fields
  await page.reload();
  await page.locator('[data-test="login-button"]').click();
  const errorMessage2 = page.locator('[data-test="error"]');
  await expect(errorMessage2).toBeVisible();
  await expect(errorMessage2).toContainText('Epic sadface: Username is required');

  // 4. Edge Case: Locked out user
  await page.reload();
  await page.locator('[data-test="username"]').fill('locked_out_user');
  await page.locator('[data-test="password"]').fill('secret_sauce');
  await page.locator('[data-test="login-button"]').click();
  const errorMessage3 = page.locator('[data-test="error"]');
  await expect(errorMessage3).toBeVisible();
  await expect(errorMessage3).toContainText('Epic sadface: Sorry, this user has been locked out.');
});
