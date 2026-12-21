# AutoQA Nexus

An AI QA agent built with Node.js, Playwright and Google Gemini.
Give it a URL and a requirement. It will:

1. Inspect the live page (real elements, no guessed selectors)
2. Design positive, negative, boundary and edge-case tests
3. Write Playwright tests into `generated-tests/`
4. Run them and, on failure, write a Jira-ready `bug_report.md`

## Setup

```bash
npm install
npx playwright install chromium
cp .env.example .env     # then add your GEMINI_API_KEY
```

## Run

```bash
node src/agent.js "Test the login page at https://www.saucedemo.com. Cover valid, invalid, empty and locked-out users."
```

## Structure

```
src/
  agent.js                  the agent loop (ask Gemini -> run tools -> repeat)
  prompt.js                 the system prompt / rules
  tools/
    index.js                tool definitions + dispatcher
    inspectWebPage.js       reads real elements from the page
    saveFile.js             saves tests and reports (safe folders only)
    runPlaywrightTest.js    runs a test file, returns pass/fail
generated-tests/            AI-written tests land here
reports/                    extra reports
bug_report.md               created when a real bug is found
```

## Notes
- `saveFile` can only write to `generated-tests/`, `reports/` and `bug_report.md`.
- The loop stops after 15 steps as a safety limit.
