# Run this from the project folder (the one that contains package.json).
$ErrorActionPreference = 'Stop'
if (-not (Test-Path 'package.json')) { Write-Host 'Run this inside the folder that contains package.json'; exit 1 }
function W($rel, $text) {
  $full = Join-Path (Get-Location).Path $rel
  [IO.File]::WriteAllText($full, $text, (New-Object Text.UTF8Encoding($false)))
  Write-Host "Wrote $rel"
}

W 'playwright.config.js' @'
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
'@

W 'package.json' @'
{
  "name": "autoqa-nexus",
  "version": "1.0.0",
  "description": "AI QA agent (Gemini): inspects a page, writes Playwright tests, runs them, and reports bugs.",
  "main": "src/agent.js",
  "type": "commonjs",
  "scripts": {
    "agent": "node src/agent.js",
    "test": "playwright test",
    "ui": "node src/server.js",
    "qa": "node src/runTests.js",
    "report": "node src/bugReport.js"
  },
  "dependencies": {
    "@google/genai": "^1.0.0",
    "dotenv": "^16.4.5"
  },
  "devDependencies": {
    "@playwright/test": "^1.49.0"
  }
}
'@

W 'src\prompt.js' @'
// The agent's "personality" and rules live here, so they are easy to edit.
module.exports = `You are AutoQA Nexus, an autonomous Senior SDET and QA agent.
Your job is to run an end-to-end testing workflow using your tools.

Workflow:
1. When given a URL, ALWAYS call inspectWebPage first to get the real elements.
2. Design Positive, Negative, Boundary Value and Edge-Case scenarios.
3. Write clean Playwright (JavaScript, CommonJS) tests using getByRole, getByLabel
   or getByPlaceholder. If an element has a data-test attribute and no good role/label,
   you may use page.locator('[data-test="..."]'). Save the file with saveFile
   inside the "generated-tests" folder, named *.spec.js.
4. Run the tests with runPlaywrightTest. After every run the project saves a
   separate bug report for this task in the bug-reports folder. Do NOT write bug reports yourself.
5. If a test failed because of a test problem (locator break, timeout), fix the test
   with saveFile and run again (max 2 retries). If the failure is a real product bug,
   leave it: the automatic bug report already covers it.

Rules:
- Never invent selectors. Use only what inspectWebPage returned.
- Keep code simple, readable and CI/CD friendly.
- After all tool calls, give a short summary (mention the bug report path if runPlaywrightTest returns one) of what you did and the results.`;
'@

W 'src\bugReport.js' @'
// Reads Playwright's JSON results and writes a Jira-ready bug_report.md
// automatically for every failed test. No AI needed for this step.
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const RESULTS = path.join(ROOT, 'reports', 'results.json');
const OUT_DIR = path.join(ROOT, 'bug-reports');
const MARK = '<!-- autoqa-generated -->'; // lets us safely remove our own stale report

const stripAnsi = (s) => String(s || '').replace(/\u001b\[[0-9;]*m/g, '');

// Walk the nested suites and collect every failed test.
function collectFailures(suite, depth, parents, out) {
  const names = depth === 0 ? parents : [...parents, suite.title];
  for (const spec of suite.specs || []) {
    if (spec.ok) continue;
    const test = spec.tests[spec.tests.length - 1];
    const result = test.results[test.results.length - 1] || {};
    const shot = (result.attachments || []).find((a) => a.contentType === 'image/png');
    out.push({
      title: [...names, spec.title].join(' > '),
      file: spec.file,
      line: spec.line,
      browser: test.projectName || 'chromium',
      message: stripAnsi((result.error && result.error.message) || 'No error message'),
      screenshot: shot && shot.path ? path.relative(ROOT, shot.path) : null,
    });
  }
  for (const child of suite.suites || []) collectFailures(child, depth + 1, names, out);
}

// Same triage rules as the agent: locator break, timeout, or assertion mismatch.
function classify(msg) {
  if (/element\(s\) not found|strict mode violation|waiting for (getBy|locator)/i.test(msg)) {
    return 'Locator problem (element missing or not unique). Verify the selector before filing as a product bug.';
  }
  if (/expect\(/.test(msg)) return 'Assertion mismatch (likely a product bug).';
  if (/timeout/i.test(msg)) return 'Timeout (slow page or blocked step).';
  return 'Unknown. Needs manual triage.';
}

function firstLine(msg) {
  return msg.split('\n').find((l) => l.trim()) || msg;
}

// One id per testing task, e.g. 2026-12-09-16-30-05_saucedemo-com
function currentRunId() {
  if (process.env.AUTOQA_RUN_ID) return process.env.AUTOQA_RUN_ID;
  return new Date().toISOString().slice(0, 19).replace(/[:T]/g, '-') + '_manual';
}

function buildReport(failures, stats, runId) {
  const date = new Date().toISOString().slice(0, 10);
  const lines = [
    MARK,
    '# Automated Bug Report',
    '',
    `**Run ID:** ${runId}`,
    ...(process.env.AUTOQA_TASK ? [`**Task:** ${process.env.AUTOQA_TASK}`] : []),
    `**Date:** ${date}`,
    `**Failed tests:** ${failures.length}` +
      (stats ? ` (passed: ${stats.expected}, skipped: ${stats.skipped})` : ''),
    '',
  ];

  failures.forEach((f, i) => {
    lines.push(
      `## BUG-${i + 1}: ${f.title}`,
      '',
      `- **Severity:** Medium (adjust after triage)`,
      `- **Browser:** ${f.browser}`,
      `- **Test file:** ${f.file}:${f.line}`,
      `- **Likely cause:** ${classify(f.message)}`,
      '',
      '**Steps to reproduce**',
      `1. Run the test "${f.title}" in ${f.file}`,
      '2. Follow the steps in that test',
      '',
      '**Expected vs actual**',
      '```',
      f.message.slice(0, 1500),
      '```',
      ''
    );
    if (f.screenshot) lines.push(`**Screenshot:** ${f.screenshot}`, '');
    lines.push('---', '');
  });
  return lines.join('\n');
}

function generateBugReport() {
  if (!fs.existsSync(RESULTS)) return { failures: 0, path: null, note: 'No results file found.' };

  const data = JSON.parse(fs.readFileSync(RESULTS, 'utf8'));
  const failures = [];
  for (const suite of data.suites || []) collectFailures(suite, 0, [], failures);

  const runId = currentRunId();
  const outFile = path.join(OUT_DIR, runId + '.md');

  if (failures.length === 0) {
    // All tests passed (for example after a retry): remove this task's report if we made one.
    if (fs.existsSync(outFile) && fs.readFileSync(outFile, 'utf8').startsWith(MARK)) fs.rmSync(outFile);
    return { failures: 0, path: null };
  }

  // Each testing task gets its own file, so earlier reports are never overwritten.
  fs.mkdirSync(OUT_DIR, { recursive: true });
  fs.writeFileSync(outFile, buildReport(failures, data.stats, runId), 'utf8');
  return {
    failures: failures.length,
    path: 'bug-reports/' + runId + '.md',
    summary: failures.map((f) => firstLine(f.title)),
  };
}

module.exports = { generateBugReport };

// Terminal mode: node src/bugReport.js
if (require.main === module) {
  const r = generateBugReport();
  console.log(r.failures ? `Bug report written: ${r.path} (${r.failures} failed)` : 'No failed tests. No bug report needed.');
}
'@

W 'src\runTests.js' @'
// One command to run every generated test and auto-create bug_report.md.
// Usage: npm run qa            (all tests)
//        npm run qa -- generated-tests/saucedemo-login.spec.js
const path = require('path');
const runPlaywrightTest = require('./tools/runPlaywrightTest');

// Name this run's bug report after the test file (or "all-tests").
const target = process.argv[2];
const label = target ? path.basename(target).replace(/\.spec\.js$/, '') : 'all-tests';
const stamp = new Date().toISOString().slice(0, 19).replace(/[:T]/g, '-');
process.env.AUTOQA_RUN_ID = stamp + '_' + label;

runPlaywrightTest({ filePath: target }).then((r) => {
  console.log(r.output);
  console.log(r.passed ? '\nAll tests passed.' : `\n${r.failedTests} test(s) failed.`);
  if (r.bugReport) console.log(`Bug report created: ${r.bugReport}`);
  process.exitCode = r.passed ? 0 : 1;
});
'@

W 'src\tools\runPlaywrightTest.js' @'
const fs = require('fs');
const path = require('path');
const { execFile } = require('child_process');
const { generateBugReport } = require('../bugReport');

const ROOT = path.resolve(__dirname, '..', '..');
const TESTS_DIR = path.join(ROOT, 'generated-tests');

// Runs one test file (or the whole generated-tests folder), then writes
// bug_report.md automatically if anything failed.
function runPlaywrightTest({ filePath } = {}) {
  const fullPath = path.resolve(ROOT, filePath || 'generated-tests');
  const allowed = fullPath === TESTS_DIR || fullPath.startsWith(TESTS_DIR + path.sep);
  if (!allowed) {
    return Promise.resolve({ passed: false, output: 'Only generated-tests/ can be run.' });
  }

  // Remove old results so a failed run can never reuse an old report.
  fs.rmSync(path.join(ROOT, 'reports', 'results.json'), { force: true });

  return new Promise((resolve) => {
    execFile(
      'npx',
      ['playwright', 'test', path.relative(ROOT, fullPath)],
      { cwd: ROOT, timeout: 120000, shell: process.platform === 'win32' },
      (error, stdout, stderr) => {
        const output = (stdout + '\n' + stderr).slice(-6000); // keep it short for the AI
        let report = { failures: 0, path: null };
        try {
          report = generateBugReport();
        } catch (err) {
          report.note = 'Could not build bug report: ' + err.message;
        }
        resolve({
          passed: !error,
          failedTests: report.failures,
          bugReport: report.path,
          output,
        });
      }
    );
  });
}

module.exports = runPlaywrightTest;
'@

W 'src\agent.js' @'
require('dotenv').config();
const { GoogleGenAI } = require('@google/genai');
const systemPrompt = require('./prompt');
const { functionDeclarations, toolFunctions } = require('./tools');

const MODEL = process.env.GEMINI_MODEL || 'gemini-3.5-flash-lite';
const MAX_STEPS = 15; // safety limit so the loop can never run forever

// Gives every testing task its own id, so each task gets its own bug report file.
function startRun(task) {
  const url = ((task.match(/https?:\/\/[^\s]+/) || [''])[0]).replace(/[.,;)]+$/, '');
  let label = 'task';
  try { label = new URL(url).hostname.replace(/^www\./, '').replace(/\./g, '-'); } catch (e) {}
  const stamp = new Date().toISOString().slice(0, 19).replace(/[:T]/g, '-');
  process.env.AUTOQA_RUN_ID = stamp + '_' + label;
  process.env.AUTOQA_TASK = task;
}

// emit() lets the caller (terminal or web UI) see what the agent is doing.
async function runAgent(task, emit = () => {}) {
  if (!process.env.GEMINI_API_KEY) {
    throw new Error('Missing GEMINI_API_KEY. Add it to your .env file.');
  }
  startRun(task);
  const ai = new GoogleGenAI({ apiKey: process.env.GEMINI_API_KEY });
  const contents = [{ role: 'user', parts: [{ text: task }] }];

  for (let step = 1; step <= MAX_STEPS; step++) {
    emit({ type: 'thinking', step });
    const response = await ai.models.generateContent({
      model: MODEL,
      contents,
      config: {
        systemInstruction: systemPrompt,
        tools: [{ functionDeclarations }],
      },
    });

    // Keep Gemini's reply in the history.
    contents.push(response.candidates[0].content);

    const calls = response.functionCalls || [];

    // No tool calls: Gemini is done.
    if (calls.length === 0) {
      emit({ type: 'summary', text: response.text });
      return response.text;
    }

    // Run every tool Gemini asked for and send the results back.
    const resultParts = [];
    for (const call of calls) {
      emit({ type: 'tool', step, name: call.name, args: call.args });

      let result;
      try {
        result = await toolFunctions[call.name](call.args);
      } catch (err) {
        result = { error: err.message };
      }
      emit({ type: 'tool_result', name: call.name, result });
      resultParts.push({
        functionResponse: { name: call.name, response: { output: result } },
      });
    }
    contents.push({ role: 'user', parts: resultParts });
  }

  const msg = 'Stopped: reached the maximum number of steps.';
  emit({ type: 'summary', text: msg });
  return msg;
}

module.exports = { runAgent };

// Terminal mode: node src/agent.js "your task"
if (require.main === module) {
  const task = process.argv.slice(2).join(' ');
  if (!task) {
    console.log('Usage: node src/agent.js "Test the login page at https://www.saucedemo.com"');
    process.exit(1);
  }
  runAgent(task, (e) => {
    if (e.type === 'tool') console.log(`[step ${e.step}] ${e.name}`, JSON.stringify(e.args).slice(0, 120));
    if (e.type === 'summary') console.log('\n=== SUMMARY ===\n' + e.text);
  }).catch((err) => {
    console.error('Agent failed:', err.message);
    process.exitCode = 1;
  });
}
'@

W 'src\server.js' @'
// Tiny web server for the UI. Uses only Node built-ins (no Express needed).
const http = require('http');
const fs = require('fs');
const path = require('path');
require('dotenv').config();
const { runAgent } = require('./agent');

const ROOT = path.resolve(__dirname, '..');
const PORT = process.env.PORT || 3000;
let busy = false; // one run at a time

// Files the agent created or changed during this run.
function collectNewFiles(since) {
  const files = [];
  const testsDir = path.join(ROOT, 'generated-tests');
  const candidates = fs.existsSync(testsDir)
    ? fs.readdirSync(testsDir).map((f) => path.join(testsDir, f))
    : [];
  const bugDir = path.join(ROOT, 'bug-reports');
  if (fs.existsSync(bugDir)) {
    fs.readdirSync(bugDir).forEach((f) => candidates.push(path.join(bugDir, f)));
  }

  for (const full of candidates) {
    if (fs.existsSync(full) && fs.statSync(full).isFile() && fs.statSync(full).mtimeMs >= since) {
      files.push({ path: path.relative(ROOT, full), content: fs.readFileSync(full, 'utf8') });
    }
  }
  return files;
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://localhost');

  if (url.pathname === '/') {
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    return res.end(fs.readFileSync(path.join(ROOT, 'public', 'index.html')));
  }

  if (url.pathname === '/run') {
    res.writeHead(200, {
      'Content-Type': 'text/event-stream',
      'Cache-Control': 'no-cache',
      Connection: 'keep-alive',
    });
    const send = (obj) => res.write(`data: ${JSON.stringify(obj)}\n\n`);
    const task = url.searchParams.get('task');

    if (!task) { send({ type: 'error', message: 'No task given.' }); return res.end(); }
    if (busy) { send({ type: 'error', message: 'A run is already in progress.' }); return res.end(); }

    busy = true;
    const startedAt = Date.now() - 1000;
    try {
      await runAgent(task, send);
      send({ type: 'files', files: collectNewFiles(startedAt) });
    } catch (err) {
      send({ type: 'error', message: err.message });
    }
    busy = false;
    send({ type: 'done' });
    return res.end();
  }

  res.writeHead(404);
  res.end('Not found');
});

server.listen(PORT, () => console.log(`AutoQA Nexus UI running at http://localhost:${PORT}`));
'@

Write-Host ''
Write-Host 'Done. Now run: npm run qa'