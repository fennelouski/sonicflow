#!/usr/bin/env node
// Takes the still pictures the home page shows when its 3D story is off (Site/story/*.jpg), and the social card
// (Site/social.png). Run it after changing Site/story/story.js or the decks it shows:
//   node scripts/build-site.mjs && node scripts/story-stills.mjs && node scripts/build-site.mjs
// Needs Playwright with Chromium.
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const { chromium } = createRequire(import.meta.url)('playwright');
const site = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../Site'), dist = path.join(site, 'dist');
const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.png': 'image/png', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml', '.woff2': 'font/woff2' };
const server = http.createServer((q, r) => {
  const file = path.join(dist, q.url === '/' ? 'index.html' : q.url);
  fs.readFile(file, (e, data) => { r.writeHead(e ? 404 : 200, { 'content-type': types[path.extname(file)] || 'text/plain' }); r.end(data); });
});
await new Promise((done) => server.listen(0, done));
const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });

async function open(width, height) {
  const page = await browser.newPage({ viewport: { width, height } });
  await page.goto(`http://localhost:${server.address().port}/`);
  await page.waitForFunction(() => window.sonicflowStory, null, { timeout: 60000 });
  await page.waitForLoadState('networkidle');
  await page.waitForTimeout(1000);
  return page;
}
const at = (page, name, p, still) => page.evaluate(([n, f, s]) => {
  const c = window.sonicflowStory.chapters.find((x) => x.name === n), y = c.top + c.run * f;
  scrollTo(0, y); window.sonicflowStory.drawAt(y, s);
}, [name, p, still]);

const page = await open(1200, 900);
await page.addStyleTag({ content: '.pin,.top{visibility:hidden}' });
for (const [name, p] of Object.entries({ hero: 0, apps: 0.4, press: 0.6, rack: 0.6, log: 0.8, mac: 0.15, phone: 0, night: 0.93 })) {
  await at(page, name, p, true);
  await page.waitForTimeout(300);
  await page.screenshot({ path: path.join(site, 'story', `${name}.jpg`), type: 'jpeg', quality: 82 });
}
const card = await open(1200, 630);
await card.addStyleTag({ content: '.top nav,.acts,.fine{display:none!important}.home h1{font-size:62px!important}.say p{font-size:23px!important}' });
await at(card, 'hero', 0, false);
await card.waitForTimeout(500);
await card.screenshot({ path: path.join(site, 'social.png') });
await browser.close();
server.close();
