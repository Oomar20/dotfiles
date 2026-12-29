#!/usr/bin/env node
// Screenshot a page at desktop, tablet and phone size and report layout faults.
// usage: node shot.mjs <url|file> <outDir> [--full] [--sizes 1440x900,390x844] [--dark] [--scroll <css selector>]
// Needs Node 22+ and Google Chrome or Chromium (set CHROME to override). No npm packages.
import { spawn } from 'node:child_process';
import { mkdtempSync, mkdirSync, writeFileSync, rmSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const args = process.argv.slice(2);
const flag = n => args.includes(n);
const opt = (n, d) => (args.includes(n) ? args[args.indexOf(n) + 1] : d);
const [target, outDir] = args;
if (!target || !outDir) { console.error('usage: node shot.mjs <url|file> <outDir> [--full] [--sizes WxH,...] [--dark]'); process.exit(2); }
const url = /^https?:|^file:/.test(target) ? target : pathToFileURL(resolve(target)).href;
const sizes = opt('--sizes', '1440x900,768x1024,390x844').split(',').map(s => s.split('x').map(Number));
const bin = process.env.CHROME || ['/usr/bin/google-chrome', '/usr/bin/chromium', '/usr/bin/chromium-browser'].find(existsSync);
if (!bin) { console.error('Chrome not found. Set CHROME=/path/to/chrome'); process.exit(2); }
mkdirSync(outDir, { recursive: true });

const profile = mkdtempSync(join(tmpdir(), 'shot-'));
const chrome = spawn(bin, ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`, '--hide-scrollbars', '--no-first-run', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
const sleep = ms => new Promise(r => setTimeout(r, ms));

// Runs in the page.
function audit() {
  const out = { overflow: [], contrast: [], small: [], targets: [] };
  const W = document.documentElement.clientWidth;
  const name = e => e.tagName.toLowerCase() + (e.id ? '#' + e.id : '') + (typeof e.className === 'string' && e.className ? '.' + e.className.trim().split(/\s+/)[0] : '');
  const cv = document.createElement('canvas').getContext('2d', { willReadFrequently: true });
  const rgba = c => { cv.clearRect(0, 0, 1, 1); cv.fillStyle = c; cv.fillRect(0, 0, 1, 1); const d = cv.getImageData(0, 0, 1, 1).data; return [d[0], d[1], d[2], d[3] / 255]; };
  const lum = c => { const f = c.slice(0, 3).map(v => (v /= 255) <= .03928 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4); return .2126 * f[0] + .7152 * f[1] + .0722 * f[2]; };
  if (document.documentElement.scrollWidth > W + 1)
    for (const e of document.body.querySelectorAll('*')) { const r = e.getBoundingClientRect(); if (r.width && r.right > W + 1 && !e.closest('svg')) out.overflow.push(`${name(e)} reaches ${Math.round(r.right)}px of ${W}px`); }
  for (const e of document.body.querySelectorAll('*')) {
    const s = getComputedStyle(e), r = e.getBoundingClientRect();
    if (!r.width || !r.height || s.visibility === 'hidden') continue;
    const text = [...e.childNodes].filter(n => n.nodeType === 3).map(n => n.data.trim()).join(' ').trim();
    if (text && !e.closest('svg')) {
      const px = parseFloat(s.fontSize);
      if (px < 14) out.small.push(`${name(e)} ${px}px "${text.slice(0, 30)}"`);
      let b = null, unknown = false;
      for (let p = e; p; p = p.parentElement) { const ps = getComputedStyle(p); if (ps.backgroundImage !== 'none') { unknown = true; break; } const c = rgba(ps.backgroundColor); if (c[3] === 1) { b = c; break; } if (c[3] > 0) { unknown = true; break; } }
      if (!unknown) { b ??= [255, 255, 255, 1]; const f = rgba(s.color), [x, y] = [lum(f), lum(b)].sort((m, n) => n - m), k = (x + .05) / (y + .05), need = px >= 24 || (px >= 18.66 && s.fontWeight >= 700) ? 3 : 4.5; if (k < need) out.contrast.push(`${name(e)} ${k.toFixed(1)}:1, needs ${need}:1 "${text.slice(0, 30)}"`); }
    }
    if (e.matches('a,button,input,select,textarea,[role=button]') && s.display !== 'inline' && (r.height < 24 || r.width < 24)) out.targets.push(`${name(e)} ${Math.round(r.width)}x${Math.round(r.height)}`);
  }
  for (const k in out) out[k] = [...new Set(out[k])].slice(0, 8);
  out.height = document.documentElement.scrollHeight;
  out.fontsFailed = [...document.fonts].filter(f => f.status === 'error').map(f => f.family);
  out.brokenImages = [...document.images].filter(i => i.complete && !i.naturalWidth).map(i => i.src.slice(-60));
  return out;
}

let bad = 0;
try {
  const ws = await new Promise((ok, no) => {
    let buf = '';
    chrome.stderr.on('data', d => { buf += d; const m = buf.match(/ws:\/\/\S+/); if (m) { const w = new WebSocket(m[0]); w.onopen = () => ok(w); w.onerror = no; } });
    setTimeout(() => no(new Error('Chrome did not start')), 15000).unref();
  });
  let id = 0; const wait = new Map(), handlers = new Map();
  ws.onmessage = m => { const d = JSON.parse(m.data); if (d.id) { const p = wait.get(d.id); wait.delete(d.id); d.error ? p[1](new Error(d.error.message)) : p[0](d.result); } else handlers.get(d.sessionId)?.(d); };
  const send = (method, params = {}, sessionId) => new Promise((ok, no) => { wait.set(++id, [ok, no]); ws.send(JSON.stringify({ id, method, params, sessionId })); });

  // All sizes run at once, each in its own tab.
  const reports = await Promise.all(sizes.map(async ([w, h]) => {
    const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
    const { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
    const cdp = (m, p) => send(m, p, sessionId);
    const errors = []; let loaded; const load = new Promise(r => (loaded = r));
    handlers.set(sessionId, d => {
      if (d.method === 'Page.loadEventFired') loaded();
      if (d.method === 'Runtime.exceptionThrown') errors.push(d.params.exceptionDetails.exception?.description?.split('\n')[0] || d.params.exceptionDetails.text);
      if (d.method === 'Runtime.consoleAPICalled' && d.params.type === 'error') errors.push(d.params.args.map(a => a.value ?? a.description).join(' '));
      if (d.method === 'Log.entryAdded' && d.params.entry.level === 'error') errors.push(d.params.entry.text);
    });
    await cdp('Page.enable'); await cdp('Runtime.enable'); await cdp('Log.enable');
    await cdp('Emulation.setDeviceMetricsOverride', { width: w, height: h, deviceScaleFactor: 1, mobile: w < 768 });
    await cdp('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-color-scheme', value: flag('--dark') ? 'dark' : 'light' }] });
    await cdp('Page.navigate', { url });
    await Promise.race([load, sleep(20000)]);
    const run = async e => { const r = await cdp('Runtime.evaluate', { expression: e, awaitPromise: true, returnByValue: true }); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text); return r.result.value; };
    await run('document.fonts.ready.then(()=>1)');
    // Scroll through once so lazy content loads, then return to the top.
    await run('(async()=>{for(let y=0;y<document.documentElement.scrollHeight;y+=innerHeight){scrollTo(0,y);await new Promise(r=>setTimeout(r,120))}scrollTo(0,0);await new Promise(r=>setTimeout(r,900))})()');
    if (flag('--scroll')) await run(`(async()=>{document.querySelector(${JSON.stringify(opt('--scroll'))}).scrollIntoView({behavior:'instant',block:'center'});await new Promise(r=>setTimeout(r,1200))})()`);
    const a = await run(`(${audit})()`);
    const shoot = async (file, p = {}) => { const { data } = await cdp('Page.captureScreenshot', { format: 'png', ...p }); writeFileSync(join(outDir, file), Buffer.from(data, 'base64')); };
    await shoot(`${w}.png`);
    if (flag('--full')) await shoot(`${w}-full.png`, { captureBeyondViewport: true, clip: { x: 0, y: 0, width: w, height: Math.min(a.height, 16000), scale: 1 } });
    const { height, ...rest } = a, problems = Object.entries({ errors: [...new Set(errors)], ...rest }).filter(([, v]) => v.length);
    await send('Target.closeTarget', { targetId });
    bad += problems.length;
    return [`${w}x${h}: page ${height}px tall, ${problems.length ? 'PROBLEMS' : 'clean'}`, ...problems.flatMap(([k, v]) => [`  ${k}:`, ...v.map(x => `    ${x}`)])].join('\n');
  }));
  console.log(reports.join('\n'));
  await send('Browser.close').catch(() => {});
} finally {
  // Let Chrome finish writing its profile before removing it; a leftover temp folder is not a failure.
  const gone = new Promise(r => { if (chrome.exitCode !== null || chrome.signalCode) r(); else chrome.once('exit', r); });
  await Promise.race([gone, sleep(3000)]);
  chrome.kill(); await gone;
  try { rmSync(profile, { recursive: true, force: true, maxRetries: 10, retryDelay: 100 }); } catch {}
}
process.exitCode = bad ? 1 : 0;
