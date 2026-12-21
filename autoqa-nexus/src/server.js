// Tiny web server for the UI. Uses only Node built-ins (no Express needed).
const http = require('http');
const fs = require('fs');
const path = require('path');
require('dotenv').config();
const { runAgent } = require('./agent');

const ROOT = path.resolve(__dirname, '..');
const PORT = process.env.PORT || 3000;
const BUG_DIR = path.join(ROOT, 'bug-reports');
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

  // List of saved bug reports, newest first.
  if (url.pathname === '/reports') {
    const list = fs.existsSync(BUG_DIR)
      ? fs.readdirSync(BUG_DIR)
          .filter((f) => f.endsWith('.md'))
          .map((f) => ({ name: f, time: fs.statSync(path.join(BUG_DIR, f)).mtimeMs }))
          .sort((a, b) => b.time - a.time)
      : [];
    res.writeHead(200, { 'Content-Type': 'application/json' });
    return res.end(JSON.stringify(list));
  }

  // One saved bug report. basename() blocks paths like ../../.env
  if (url.pathname === '/report') {
    const name = path.basename(url.searchParams.get('name') || '');
    const full = path.join(BUG_DIR, name);
    if (!name.endsWith('.md') || !fs.existsSync(full)) {
      res.writeHead(404);
      return res.end('Report not found');
    }
    res.writeHead(200, { 'Content-Type': 'text/markdown; charset=utf-8' });
    return res.end(fs.readFileSync(full, 'utf8'));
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