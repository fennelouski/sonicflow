// Every page of the built website fits a 390px-wide phone screen without scrolling sideways.
// Run after scripts/build-site.mjs. Needs Playwright.
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path'), assert = require('assert');
const dist = path.resolve(__dirname, '../../Site/dist');

(async () => {
  const pages = [];
  const walk = (d) => fs.readdirSync(d, { withFileTypes: true }).forEach((e) => {
    const p = path.join(d, e.name);
    if (e.isDirectory()) walk(p); else if (p.endsWith('.html')) pages.push(p);
  });
  walk(dist);
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 390, height: 800 } });
  const wide = [];
  for (const file of pages) {
    await page.goto('file://' + file);
    const width = await page.evaluate(() => document.documentElement.scrollWidth);
    if (width > 390) wide.push(`${path.relative(dist, file)} is ${width}px wide`);
  }
  await browser.close();
  assert.deepStrictEqual(wide, [], wide.join('\n'));
  console.log(`site layout passed: ${pages.length} pages fit 390px`);
})().catch((e) => { console.error(e.message); process.exit(1); });
