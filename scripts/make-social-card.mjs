#!/usr/bin/env node
// Renders Site/social.png (1200×630), the image shown when the site is shared. Run after changing the
// tagline. Needs Playwright with Chromium; the site build itself doesn't.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const site = path.join(root, 'Site');
const config = JSON.parse(fs.readFileSync(path.join(site, 'site.json'), 'utf8'));
const name = config.appName || 'SonicFlow';
const { chromium } = createRequire(import.meta.url)('playwright');

const keys = ['Print mix', 'Stems', 'New track', 'Route', 'Color', 'Loop on', 'Send to RX', 'Marker', 'Save copy'];
const html = `<!doctype html><html><head><meta charset="utf-8"><base href="${pathToFileURL(site + '/').href}">
<link rel="stylesheet" href="styles.css"><style>
body{margin:0;width:1200px;height:630px;overflow:hidden}
.card{width:1200px;height:630px;display:flex;align-items:center;gap:56px;padding:0 72px;box-sizing:border-box;background:#141517;font-family:'IBM Plex Sans';color:#F2F3F4}
.text{flex:1;display:flex;flex-direction:column;gap:22px}
.brand{display:flex;align-items:center;gap:14px;font-size:30px;font-weight:700}
h1{margin:0;font-size:70px;line-height:1.02;letter-spacing:-.02em}
p{margin:0;font-size:26px;color:#A9AFB6;line-height:1.35}
.grid{width:430px;background:#1B1D20;border:1px solid #33373D;border-radius:18px;padding:22px;display:grid;grid-template-columns:repeat(3,1fr);gap:12px}
.sk{height:92px;border:1px solid #33373D;border-radius:10px;background:#22252A;display:flex;align-items:flex-end;padding:10px;font-size:17px;box-sizing:border-box}
.sk.on{background:#F2A93B;border-color:#F2A93B;color:#141517;font-weight:600}.sk.ok{border-color:#4FD1B5;color:#4FD1B5}
.m{font-family:'IBM Plex Mono';font-size:18px;letter-spacing:.08em;text-transform:uppercase;color:#F2A93B}
</style></head><body><div class="card"><div class="text">
<div class="brand"><img src="icon.svg" width="48" height="48" alt="">${name}</div>
<h1>Studio automation you own.</h1>
<p>Macros, decks and control surfaces for your DAW and every other Mac app.</p>
<div class="m">Free · No account · Works offline</div>
</div><div class="grid">${keys.map((k, i) => `<div class="sk${i === 0 ? ' on' : i === 5 ? ' ok' : ''}">${k}</div>`).join('')}</div></div></body></html>`;

const tmp = path.join(site, '.social-card.html');
fs.writeFileSync(tmp, html);
const browser = await chromium.launch();
try {
  const page = await browser.newPage({ viewport: { width: 1200, height: 630 } });
  await page.goto(pathToFileURL(tmp).href);
  await page.evaluate(() => document.fonts.ready);
  await page.screenshot({ path: path.join(site, 'social.png') });
} finally {
  await browser.close();
  fs.rmSync(tmp, { force: true });
}
console.log('Wrote Site/social.png');
