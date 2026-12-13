// End-to-end check of the phone surface against the real server.
// Run from the repo root after `swift build` and `npm run build` in Surfaces:
//   node Tests/Surface/e2e.js            (SCREENSHOTS=dir to save screenshots, SCALE=2 for sharp ones)
// Needs Playwright (preinstalled in CI images, or `npm i -g playwright`).
const { chromium } = require('playwright');
const { spawn } = require('child_process');
const fs = require('fs'), os = require('os'), path = require('path');
const assert = require('assert');

const repo = path.resolve(__dirname, '../..');
const lib = fs.mkdtempSync(path.join(os.tmpdir(), 'sonicflow-e2e-'));
fs.mkdirSync(path.join(lib, 'personal/packs'), { recursive: true });
for (const p of ['pro-tools-starter', 'studio-utilities']) fs.cpSync(path.join(repo, 'Packs', p), path.join(lib, 'personal/packs', p), { recursive: true });
// A personal deck with icons: an image in the library, an SF Symbol (drawn only on a Mac, so a text glyph here),
// and a path outside the library, which must not be served.
fs.mkdirSync(path.join(lib, 'personal/decks'), { recursive: true });
fs.mkdirSync(path.join(lib, 'personal/icons'), { recursive: true });
const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64');
fs.writeFileSync(path.join(lib, 'personal/icons/logo.png'), png);
const outside = path.join(os.tmpdir(), 'sonicflow-e2e-outside.png');
fs.writeFileSync(outside, png);
fs.writeFileSync(path.join(lib, 'personal/decks/zz-icons.json'), JSON.stringify({
  schemaVersion: 1, id: 'icons', name: 'Icons', rows: 2, columns: 2, buttons: [
    { id: 'i0', position: 0, label: 'Logo', icon: 'personal/icons/logo.png', commandID: 'pt-print-mix' },
    { id: 'i1', position: 1, label: 'Play', icon: 'sf:play.fill' },
    { id: 'i2', position: 2, label: 'Outside', icon: outside },
    { id: 'i3', position: 3, label: 'Up', icon: '../../../etc/hosts.png' },
  ] }));

const cli = path.join(repo, '.build/debug/sonicflow-cli');
const shots = process.env.SCREENSHOTS;

function serve() {
  return new Promise((resolve, reject) => {
    const proc = spawn(cli, ['--library', lib, 'serve', '--port', '0', '--bind', '127.0.0.1', '--pair', '--room', 'Room A'],
      { env: { ...process.env, SONICFLOW_SURFACE_ROOT: path.join(repo, 'Surfaces/dist') } });
    let out = '';
    proc.stdout.on('data', d => {
      out += d;
      const port = /127\.0\.0\.1:(\d+)/.exec(out), code = /Pairing code: (\d{6})/.exec(out);
      if (port && code) resolve({ proc, port: port[1], code: code[1] });
    });
    proc.on('exit', c => reject(new Error('server exited ' + c + '\n' + out)));
  });
}

(async () => {
  const { proc, port, code } = await serve();
  const base = `http://127.0.0.1:${port}/`;
  const browser = await chromium.launch();
  const shot = async (page, name) => shots && page.screenshot({ path: path.join(shots, name + '.png') });
  try {
    const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: Number(process.env.SCALE || 1) });
    const page = await ctx.newPage();
    const errors = [];
    page.on('pageerror', e => errors.push(String(e)));

    await page.goto(base);
    await shot(page, 'pair');
    await page.fill('#pc', code === '000000' ? '111111' : '000000');
    await page.click('button[type=submit]:has-text("Pair")');
    assert.match(await (await page.waitForSelector('[role=alert]')).textContent(), /doesn't match/);

    await page.fill('#pc', code);
    await page.click('button[type=submit]:has-text("Pair")');
    await page.waitForSelector('.grid button');
    assert.deepStrictEqual(await page.$$eval('.tabs button', b => b.map(x => x.textContent)), ['Tracking', 'Editing', 'Mixing', 'Delivery', 'Stream Deck +', 'Inserts', 'Tools', 'Icons']);
    assert.match(await page.textContent('header.top'), /Room A.*Connected/);

    await page.click('.tabs button:has-text("Mixing")');
    assert.strictEqual(await page.$$eval('.grid button:not(.empty)', b => b.length), 12);
    await shot(page, 'deck');

    // Pro Tools steps are Mac only, so on Linux the press fails and the surface says why.
    await page.click('.grid button:has-text("Print mix")');
    assert.match(await (await page.waitForSelector('.toast')).textContent(), /Print mix: .*only works in the Mac app/);
    // The failed key gets a red outline from the snapshot, as on a Stream Deck, not only a toast.
    await page.waitForSelector('.grid button.failed:has-text("Print mix")');
    await shot(page, 'deck-failed');

    await page.click('.tabs button:has-text("Icons")');
    await page.waitForSelector('.grid button:has-text("Logo") img.ic');
    assert.match(await page.getAttribute('.grid button:has-text("Logo") img.ic', 'src'), /^data:image\/png;base64,/);
    assert.strictEqual(await page.textContent('.grid button:has-text("Play") .ic'), '▶');
    assert.strictEqual(await page.$$eval('.grid button:has-text("Outside") .ic, .grid button:has-text("Up") .ic', e => e.length), 0, 'files outside the library are not served');
    assert.ok(await page.$('.grid button.failed:has-text("Logo")'), 'a key on another deck that runs the failed command is outlined too');
    await shot(page, 'icons');

    await page.click('nav.bottom button:has-text("Search")');
    await page.fill('#q', 'hello');
    await page.waitForSelector('.results .row');
    await page.click('.results .row button:has-text("Run")');
    await shot(page, 'search');

    await page.click('nav.bottom button:has-text("Mixer")');
    await page.waitForSelector('text=No mixer connection yet');
    await shot(page, 'mixer');

    await page.reload();
    await page.waitForSelector('.grid button');

    // Revoked or unknown tokens go back to pairing.
    await page.evaluate(() => localStorage.setItem('sf.token', 'bogus'));
    await page.reload();
    await page.waitForSelector('#pc');

    assert.deepStrictEqual(errors, []);
    console.log('surface e2e passed');
  } finally {
    await browser.close();
    proc.kill();
    fs.rmSync(lib, { recursive: true, force: true });
    fs.rmSync(outside, { force: true });
  }
})().catch(e => { console.error(e); process.exit(1); });
