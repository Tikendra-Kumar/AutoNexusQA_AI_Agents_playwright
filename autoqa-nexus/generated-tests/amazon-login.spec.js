const { test, expect } = require('@playwright/test');

test.describe('Amazon Login Functionality Tests', () => {
  test('Navigate to sign-in page and verify elements', async ({ page }) => {
    await page.goto('https://www.amazon.in/');
    
    // Click Sign In link from top navigation
    const signInLink = page.locator('text=Hello, sign in').first();
    await signInLink.click();

    // Verify we are on the sign-in page by checking for email/phone input
    const emailInput = page.locator('input[name="email"]');
    await expect(emailInput).toBeVisible();

    const continueButton = page.locator('input[id="continue"]');
    await expect(continueButton).toBeVisible();
  });

  test('Attempt login with invalid/unregistered email or phone number', async ({ page }) => {
    await page.goto('https://www.amazon.in/');
    await page.locator('text=Hello, sign in').first().click();

    const emailInput = page.locator('input[name="email"]');
    await emailInput.fill('invalid_email_test_123456@example.com');
    
    await page.locator('input[id="continue"]').click();

    // Verify error message for non-existent account
    const errorBox = page.locator('.a-alert-heading');
    await expect(errorBox).toBeVisible();
    await expect(errorBox).toContainText('There was a problem');
  });

  test('Attempt login with empty email or phone number', async ({ page }) => {
    await page.goto('https://www.amazon.in/');
    await page.locator('text=Hello, sign in').first().click();

    // Click continue without entering anything
    await page.locator('input[id="continue"]').click();

    // Verify inline error message
    const inlineError = page.locator('#auth-email-missing-alert');
    await expect(inlineError).toBeVisible();
    await expect(inlineError).toContainText('Enter your email or mobile phone number');
  });
});
