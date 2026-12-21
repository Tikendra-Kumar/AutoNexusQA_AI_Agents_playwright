const { chromium } = require('@playwright/test');

// Opens the page in a real browser and returns the interactive elements.
async function inspectWebPage({ url }) {
  const browser = await chromium.launch({ headless: true });
  try {
    const page = await browser.newPage();
    await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 30000 });
    await page.waitForLoadState('networkidle').catch(() => {});

    const elements = await page.evaluate(() => {
      const nodes = document.querySelectorAll(
        'button, input, select, textarea, a[href], [role="button"], form'
      );
      return Array.from(nodes).slice(0, 80).map((el) => {
        const labelEl = el.id ? document.querySelector(`label[for="${el.id}"]`) : null;
        return {
          tag: el.tagName.toLowerCase(),
          type: el.getAttribute('type'),
          role: el.getAttribute('role'),
          id: el.id || null,
          name: el.getAttribute('name'),
          dataTest: el.getAttribute('data-test') || el.getAttribute('data-testid'),
          placeholder: el.getAttribute('placeholder'),
          ariaLabel: el.getAttribute('aria-label'),
          label: labelEl ? labelEl.innerText.trim() : null,
          text: (el.innerText || el.value || '').trim().slice(0, 60) || null,
          href: el.getAttribute('href'),
        };
      });
    });

    return { url, title: await page.title(), elementCount: elements.length, elements };
  } finally {
    await browser.close();
  }
}

module.exports = inspectWebPage;
