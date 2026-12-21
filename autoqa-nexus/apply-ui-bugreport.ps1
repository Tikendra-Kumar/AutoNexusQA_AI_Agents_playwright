# Updates the web page so it shows the bug report after a run.
# Run this from the project folder (the one that contains package.json).
$ErrorActionPreference = 'Stop'
if (-not (Test-Path 'package.json')) { Write-Host 'Run this inside the folder that contains package.json'; exit 1 }
function W($rel, $text) {
  $full = Join-Path (Get-Location).Path $rel
  [IO.File]::WriteAllText($full, $text, (New-Object Text.UTF8Encoding($false)))
  Write-Host "Wrote $rel"
}

W 'src\server.js' @'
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
'@

W 'public\index.html' @'
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>AutoQA Nexus</title>
<style>
  :root { --bg:#f6f7f9; --card:#fff; --text:#1c1f24; --muted:#6b7280; --line:#e2e5ea; --accent:#2f6fed; --ok:#16a34a; --bad:#dc2626; --code:#0f172a; }
  @media (prefers-color-scheme: dark) {
    :root { --bg:#111418; --card:#1a1e24; --text:#e8eaed; --muted:#9aa3af; --line:#2c323b; --accent:#5b8cff; --ok:#4ade80; --bad:#f87171; }
  }
  * { box-sizing: border-box; }
  body { margin:0; font-family: system-ui, Segoe UI, Roboto, sans-serif; background:var(--bg); color:var(--text); }
  main { max-width: 860px; margin: 0 auto; padding: 24px 16px 60px; }
  h1 { font-size: 22px; margin: 0 0 4px; }
  .sub { color: var(--muted); margin: 0 0 20px; font-size: 14px; }
  .card { background:var(--card); border:1px solid var(--line); border-radius:10px; padding:16px; margin-bottom:16px; }
  label { display:block; font-size:13px; color:var(--muted); margin:0 0 4px; }
  input, textarea { width:100%; padding:10px; border:1px solid var(--line); border-radius:8px; background:var(--bg); color:var(--text); font:inherit; margin-bottom:12px; }
  textarea { min-height: 90px; resize: vertical; }
  button { background:var(--accent); color:#fff; border:0; border-radius:8px; padding:10px 18px; font:inherit; cursor:pointer; }
  button.small { padding:6px 12px; font-size:13px; }
  button.ghost { background:transparent; color:var(--accent); border:1px solid var(--line); }
  button:disabled { opacity:.5; cursor:not-allowed; }
  h2 { font-size:15px; margin:0 0 10px; }
  .log div { padding:6px 0; border-bottom:1px solid var(--line); font-size:14px; }
  .log div:last-child { border-bottom:0; }
  .ok { color: var(--ok); } .bad { color: var(--bad); } .muted { color: var(--muted); }
  pre { background:var(--code); color:#e5e7eb; padding:12px; border-radius:8px; overflow-x:auto; font-size:13px; margin:6px 0 0; white-space:pre-wrap; }
  .file { margin-bottom: 14px; }
  .file b { font-size: 13px; }
  .row { display:flex; justify-content:space-between; align-items:center; gap:8px; flex-wrap:wrap; margin-bottom:6px; }
  .row h2 { margin:0; }
  .actions { display:flex; gap:8px; }
  .history button { display:block; width:100%; text-align:left; background:transparent; color:var(--text); border:1px solid var(--line); margin-bottom:6px; font-size:13px; }
  .history button:hover { border-color: var(--accent); }
  .hidden { display:none; }
</style>
</head>
<body>
<main>
  <h1>AutoQA Nexus</h1>
  <p class="sub">Give a URL and what to test. The agent inspects the page, writes Playwright tests, runs them and reports bugs.</p>

  <div class="card">
    <label for="url">Page URL</label>
    <input id="url" value="https://www.saucedemo.com">
    <label for="req">What should be tested?</label>
    <textarea id="req">Cover valid login, invalid login, empty fields and a locked-out user.</textarea>
    <button id="run">Run tests</button>
  </div>

  <div class="card hidden" id="logCard"><h2>Live progress</h2><div class="log" id="log"></div></div>
  <div class="card hidden" id="sumCard"><h2>Summary</h2><div id="summary" style="white-space:pre-wrap"></div></div>

  <div class="card hidden" id="bugCard">
    <div class="row">
      <h2>Bug report</h2>
      <div class="actions hidden" id="bugActions">
        <button class="small ghost" id="copyBtn">Copy</button>
        <button class="small" id="dlBtn">Download</button>
      </div>
    </div>
    <div class="muted" id="bugTitle" style="font-size:13px"></div>
    <div id="bugStatus" style="margin-top:6px"></div>
    <pre id="bugBody" class="hidden"></pre>
  </div>

  <div class="card hidden" id="fileCard"><h2>Generated test files</h2><div id="files"></div></div>

  <div class="card hidden" id="histCard">
    <h2>Past bug reports</h2>
    <div class="history" id="history"></div>
  </div>
</main>

<script>
const $ = (id) => document.getElementById(id);
let current = null;      // the bug report currently shown
let lastRun = {};        // result of the last test run in this task

function addLog(text, cls) {
  const d = document.createElement('div');
  if (cls) d.className = cls;
  d.textContent = text;
  $('log').appendChild(d);
}

function showReport(name, text) {
  current = { name, text };
  $('bugCard').classList.remove('hidden');
  $('bugTitle').textContent = name;
  $('bugStatus').textContent = '';
  $('bugBody').textContent = text;
  $('bugBody').classList.remove('hidden');
  $('bugActions').classList.remove('hidden');
}

function showNoReport(message, cls) {
  current = null;
  $('bugCard').classList.remove('hidden');
  $('bugTitle').textContent = '';
  $('bugStatus').textContent = message;
  $('bugStatus').className = cls || '';
  $('bugBody').classList.add('hidden');
  $('bugActions').classList.add('hidden');
}

$('copyBtn').onclick = async () => {
  if (!current) return;
  await navigator.clipboard.writeText(current.text);
  $('copyBtn').textContent = 'Copied';
  setTimeout(() => ($('copyBtn').textContent = 'Copy'), 1500);
};

$('dlBtn').onclick = () => {
  if (!current) return;
  const a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob([current.text], { type: 'text/markdown' }));
  a.download = current.name;
  a.click();
  URL.revokeObjectURL(a.href);
};

async function loadHistory() {
  try {
    const list = await (await fetch('/reports')).json();
    $('history').innerHTML = '';
    $('histCard').classList.toggle('hidden', list.length === 0);
    list.forEach((r) => {
      const b = document.createElement('button');
      b.textContent = r.name + '   (' + new Date(r.time).toLocaleString() + ')';
      b.onclick = async () => {
        const text = await (await fetch('/report?name=' + encodeURIComponent(r.name))).text();
        showReport(r.name, text);
        $('bugCard').scrollIntoView({ behavior: 'smooth' });
      };
      $('history').appendChild(b);
    });
  } catch (e) { /* history is optional */ }
}

$('run').onclick = () => {
  const url = $('url').value.trim();
  const req = $('req').value.trim();
  if (!url) return alert('Please enter a URL.');

  lastRun = {};
  $('log').innerHTML = ''; $('summary').textContent = ''; $('files').innerHTML = '';
  $('logCard').classList.remove('hidden');
  ['sumCard', 'fileCard', 'bugCard'].forEach((id) => $(id).classList.add('hidden'));
  $('run').disabled = true;
  addLog('Starting…', 'muted');

  const task = `Test the page at ${url}. Requirements: ${req}`;
  const es = new EventSource('/run?task=' + encodeURIComponent(task));
  const finish = () => { es.close(); $('run').disabled = false; loadHistory(); };

  es.onmessage = (ev) => {
    const e = JSON.parse(ev.data);

    if (e.type === 'tool') {
      const arg = e.args && (e.args.url || e.args.filePath) ? ' → ' + (e.args.url || e.args.filePath) : '';
      addLog(`Step ${e.step}: ${e.name}${arg}`);
    }
    if (e.type === 'tool_result') {
      const r = e.result || {};
      if (e.name === 'runPlaywrightTest') {
        lastRun = { ran: true, passed: r.passed, failed: r.failedTests };
        addLog(r.passed ? '   ✔ Tests passed' : '   ✘ Tests failed', r.passed ? 'ok' : 'bad');
      }
      if (r.error) addLog('   ✘ ' + r.error, 'bad');
    }
    if (e.type === 'summary') {
      $('sumCard').classList.remove('hidden');
      $('summary').textContent = e.text;
    }
    if (e.type === 'files') {
      const isBug = (f) => /^bug-reports[\\/]/.test(f.path);
      const bugs = e.files.filter(isBug);
      const others = e.files.filter((f) => !isBug(f));

      if (bugs.length) {
        const latest = bugs[bugs.length - 1];
        showReport(latest.path.split(/[\\/]/).pop(), latest.content);
      }
      if (others.length) {
        $('fileCard').classList.remove('hidden');
        others.forEach((f) => {
          const wrap = document.createElement('div'); wrap.className = 'file';
          const name = document.createElement('b'); name.textContent = f.path;
          const code = document.createElement('pre'); code.textContent = f.content;
          wrap.append(name, code); $('files').appendChild(wrap);
        });
      }
      if (!bugs.length) {
        if (!lastRun.ran) showNoReport('The tests did not run, so no bug report was created.', 'muted');
        else if (lastRun.passed) showNoReport('No bugs found. All tests passed, so no bug report was needed.', 'ok');
        else showNoReport('Tests failed, but no bug report was created. Check the terminal for details.', 'bad');
      }
    }
    if (e.type === 'error') { addLog('Error: ' + e.message, 'bad'); }
    if (e.type === 'done') { addLog('Finished.', 'muted'); finish(); }
  };
  es.onerror = finish;
};

loadHistory(); // show earlier reports when the page opens
</script>
</body>
</html>
'@

Write-Host ''
Write-Host 'Done. Restart the server: npm run ui   (then refresh the page)'