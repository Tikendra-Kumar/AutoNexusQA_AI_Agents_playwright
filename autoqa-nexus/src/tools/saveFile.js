const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..', '..');

// Only these locations are allowed, so the AI cannot overwrite your source code.
function isAllowed(fullPath) {
  const inTests = fullPath.startsWith(path.join(ROOT, 'generated-tests') + path.sep);
  const inReports = fullPath.startsWith(path.join(ROOT, 'reports') + path.sep);
  const isBugReport = fullPath === path.join(ROOT, 'bug_report.md');
  return inTests || inReports || isBugReport;
}

async function saveFile({ filePath, content }) {
  const fullPath = path.resolve(ROOT, filePath);
  if (!isAllowed(fullPath)) {
    return { saved: false, error: 'Path not allowed. Use generated-tests/, reports/ or bug_report.md' };
  }
  fs.mkdirSync(path.dirname(fullPath), { recursive: true });
  fs.writeFileSync(fullPath, content, 'utf8');
  return { saved: true, path: path.relative(ROOT, fullPath) };
}

module.exports = saveFile;
