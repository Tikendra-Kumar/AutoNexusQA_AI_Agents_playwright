const { defineConfig } = require('@playwright/test');

module.exports = defineConfig({
  testDir: './generated-tests',
  timeout: 30000,
  retries: 0,
  // "line" is for humans, "json" is read by src/bugReport.js to build the bug report.
  reporter: [['line'], ['json', { outputFile: 'reports/results.json' }]],
  use: {
    headless: true,
    screenshot: 'only-on-failure',
    trace: 'retain-on-failure',
  },
});