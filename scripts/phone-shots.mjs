#!/usr/bin/env node
// Takes the site's phone pictures (Site/phone-*.png): the real phone page from Surfaces/, showing decks and layouts
// from the packs, with a stand-in for the Mac that sends them. Run it after changing the phone page or those packs:
//   node scripts/phone-shots.mjs && node scripts/build-site.mjs
// Needs Node 22.13 or later, and Playwright with Chromium. Nothing here needs Swift or a Mac; symbols are the
// site's own line icons (Site/story/icons.js), where a Mac sends SF Symbols.
import fs from 'node:fs';
import path from 'node:path';
import { createRequire, stripTypeScriptTypes } from 'node:module';
import { fileURLToPath } from 'node:url';
import { ICONS } from '../Site/story/icons.js';
import { tileFor } from './build-site.mjs';

const { chromium } = createRequire(import.meta.url)('playwright');
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const pub = path.join(root, 'Surfaces/public');
const json = (f) => JSON.parse(fs.readFileSync(path.join(root, 'Packs', f), 'utf8'));
const deck = (f) => { const d = json(f); return { id: d.id, name: d.name, rows: d.rows, columns: d.columns, app: d.app, appName: 'Pro Tools', buttons: d.buttons.map((b) => ({ position: b.position, label: b.label, icon: b.icon, active: false })) }; };
/** A designed page, with live rows and lit keys where a Mac would fill them in. */
const layout = (f, name, rows = {}, lit = {}) => {
  const s = json(f);
  return { id: s.id, name, width: 390, height: Math.max(...s.items.map((i) => i.y + i.height)) + 16, items: s.items.map((i) => {
    const on = lit[i.label] && i.stateRules?.at(-1);
    return { id: i.id, kind: i.kind, x: i.x, y: i.y, width: i.width, height: i.height, label: i.label, icon: i.icon ?? i.list?.icon, color: on ? on.color : i.color, textColor: on ? on.textColor : i.textColor, rows: rows[i.list?.stateKey] };
  }) };
};

const decks = ['3-mixing', '1-tracking', '2-editing', '4-delivery'].map((d) => deck(`pro-tools-starter/decks/${d}.json`));
const surfaces = [
  layout('pro-tools-starter/surfaces/pt-tracking-phone.json', 'Tracking page', {}, {}),
  layout('ableton-live-osc/surfaces/aosc-lists-phone.json', 'Markers and tracks', {
    'live.markers': ['Intro', 'Verse 1', 'Chorus 1', 'Verse 2', 'Bridge', 'Last chorus'].map((title) => ({ title })),
    'live.trackNames': ['Kick', 'Snare', 'Overheads', 'Bass DI', 'Guitars', 'Keys', 'Lead vocal', 'Doubles'].map((title, i) => ({ title, selected: i === 6 })),
  }),
];
const icons = {}, iconTiles = {};
for (const i of [...decks.flatMap((d) => d.buttons), ...surfaces.flatMap((s) => s.items)]) {
  const d = ICONS[(i.icon || '').replace('sf:', '')];
  if (!d) { if (i.icon) console.warn(`no line icon for ${i.icon}`); continue; }
  icons[i.icon] = `data:image/svg+xml;base64,${Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="96" height="96" fill="none" stroke="#000" stroke-width="1.900" stroke-linecap="round" stroke-linejoin="round"><path d="${d}"/></svg>`).toString('base64')}`;
  iconTiles[i.icon] = tileFor(i.icon);
}
const snapshot = { macName: 'Room A', room: 'Room A', appName: 'SonicFlow', decks, activeDeckID: decks[0].id, running: [], transport: true, mixer: [], surfaces, icons, iconTiles,
  theme: { background: '#18212A', surface: '#222E39', sidebar: '#10171D', border: '#2C3945', text: '#EDF2F5', textMuted: '#A4B1BC', accent: '#F2A93B', onAccent: '#141517', success: '#4FD1B5', error: '#FF9B8C', info: '#8CBBFF', radius: '8px' } };

const browser = await chromium.launch();
const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 });
const page = await ctx.newPage();
page.on('pageerror', (e) => { console.error(e); process.exitCode = 1; });
const types = { '.png': 'image/png', '.css': 'text/css', '.svg': 'image/svg+xml', '.js': 'text/javascript', '.html': 'text/html' };
await page.route('**/*', (r) => {
  const name = new URL(r.request().url()).pathname.slice(1) || 'index.html';
  if (name === 'app.js') return r.fulfill({ contentType: 'text/javascript', body: stripTypeScriptTypes(fs.readFileSync(path.join(root, 'Surfaces/src/app.ts'), 'utf8')) });
  const file = name.startsWith('art/') ? path.join(root, 'third_party', name) : path.join(pub, path.basename(name));
  return fs.existsSync(file) ? r.fulfill({ contentType: types[path.extname(file)] ?? 'application/json', body: fs.readFileSync(file) }) : r.fulfill({ status: 404 });
});
await page.routeWebSocket(/.*/, (ws) => { ws.send(JSON.stringify({ type: 'welcome' })); ws.send(JSON.stringify({ type: 'snapshot', snapshot })); });
await page.addInitScript(() => localStorage.setItem('sf.token', 'stand-in'));
await page.goto('http://phone.test/');
await page.addStyleTag({ content: `${[400, 600].map((w) => `@font-face{font-family:'Plex';font-weight:${w};src:url(data:font/woff2;base64,${fs.readFileSync(path.join(root, `Site/fonts/ibm-plex-sans-latin-${w}-normal.woff2`)).toString('base64')})}`).join('')}body,button,.r{font-family:'Plex',sans-serif!important}` });
for (const [tab, file] of [['Mixing', 'phone-deck'], ['Tracking page', 'phone-surface'], ['Markers and tracks', 'phone-lists']]) {
  await page.locator('.tabs button', { hasText: tab }).first().click();
  await page.waitForTimeout(400);
  await page.screenshot({ path: path.join(root, 'Site', `${file}.png`) });
}
await browser.close();
