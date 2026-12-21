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