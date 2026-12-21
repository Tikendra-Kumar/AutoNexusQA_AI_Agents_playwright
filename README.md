# AutoQA Nexus

AutoQA Nexus is an AI-assisted web QA tool built with Node.js, Playwright, and Google Gemini. Give it a page URL and test requirements; it inspects the page, generates Playwright tests, runs them, and creates a report when tests fail.

## Requirements

- Node.js and npm
- A Google Gemini API key
- Permission to test the target website

## Setup

Open a terminal at the repository root, then run:

```powershell
Set-Location .\autoqa-nexus
npm install
npx playwright install chromium
Copy-Item .env.example .env
```

Edit `autoqa-nexus/.env` and set your key:

```env
GEMINI_API_KEY=your_real_api_key
```

Keep the real key in `.env` only. Do not commit it or put it in `.env.example`. The default model is `gemini-3.5-flash-lite`; set `GEMINI_MODEL` in `.env` to override it.

## Run a QA task

From the `autoqa-nexus` directory, run the agent from a terminal:

```powershell
npm run agent -- "Test the login page at https://www.saucedemo.com. Cover valid, invalid, empty, and locked-out users."
```

Or start the local web interface:

```powershell
npm run ui
```

Open <http://localhost:3000>, enter a page URL and test requirements, then select **Run tests**. The UI shows live progress, generated tests, and any bug report. It runs one task at a time. Set `PORT` in `.env` to use a different port.

## Run tests and reports

```powershell
npm test
```

Run the QA wrapper to execute all generated tests and create a bug report for failures:

```powershell
npm run qa
```

Run one generated test file:

```powershell
npm run qa -- generated-tests/saucedemo-login.spec.js
```

Playwright writes JSON results to `reports/results.json`. Failed runs produce timestamped Markdown reports in `bug-reports/`. To build a report from existing Playwright results, run:

```powershell
npm run report
```

## Project layout

The application is in [`autoqa-nexus/`](./autoqa-nexus/).

```text
autoqa-nexus/
  src/
    agent.js                 Gemini agent loop
    prompt.js                Agent instructions
    server.js                Local web interface server
    runTests.js              Test runner and report entry point
    bugReport.js             Markdown bug report generator
    tools/                   Page inspection, test execution, and file tools
  public/
    index.html               Web interface
  generated-tests/           Generated Playwright tests
  reports/                   Playwright JSON results
  bug-reports/               Markdown reports for failed tests
```

The agent stops after 15 steps. Generated tests should be reviewed before relying on their results. Only test websites and accounts you are authorized to use.
