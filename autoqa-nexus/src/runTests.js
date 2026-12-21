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