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
    const cli = path.join(ROOT, 'node_modules', '@playwright', 'test', 'cli.js');
    execFile(
      process.execPath,
      [cli, 'test', path.relative(ROOT, fullPath)],
      { cwd: ROOT, timeout: 120000 },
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