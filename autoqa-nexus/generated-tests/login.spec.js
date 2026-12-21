const { test, expect } = require('@playwright/test');

test('Swag Labs Login Scenarios', async ({ page }) => {
  // 1. Positive Login
  await page.goto('https://www.saucedemo.com');
  await page.locator('[data-test="username"]').fill('standard_user');
  await page.locator('[data-test="password"]').fill('secret_sauce');
  await page.locator('[data-test="login-button"]').click();
  await expect(page).toHaveURL('https://www.saucedemo.com/inventory.html');

  // 2. Negative Login (Invalid Password)
  await page.goto('https://www.saucedemo.com');
  await page.locator('[data-test="username"]').fill('standard_user');
  await page.locator('[data-test="password"]').fill('invalid_password');
  await page.locator('[data-test="login-button"]').click();
  const error1 = page.locator('[data-test="error"]');
  await expect(error1).toBeVisible();

  // 3. Empty Fields
  await page.goto('https://www.saucedemo.com');
  await page.locator('[data-test="login-button"]').click();
  const error2 = page.locator('[data-test="error"]');
  await expect(error2).toBeVisible();

  // 4. Locked Out User
  await page.goto('https://www.saucedemo.com');
  await page.locator('[data-test="username"]').fill('locked_out_user');
  await page.locator('[data-test="password"]').fill('secret_sauce');
  await page.locator('[data-test="login-button"]').click();
  const error3 = page.locator('[data-test="error"]');
  await expect(error3).toBeVisible();
});
