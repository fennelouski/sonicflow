// End-to-end check of the phone surface against the real server.
// Run from the repo root after `swift build` and `npm run build` in Surfaces:
//   node Tests/Surface/e2e.js            (SCREENSHOTS=dir to save screenshots, SCALE=2 for sharp ones)
// Needs Playwright (preinstalled in CI images, or `npm i -g playwright`).
const { chromium } = require('playwright');
const { spawn } = require('child_process');
const fs = require('fs'), os = require('os'), path = require('path');
const assert = require('assert');

// The phone redraws on every state snapshot, so an element can be swapped out
// between finding it and measuring it: measure again until it holds still.
async function steadyBox(page, selector) {
  for (let i = 0; i < 50; i++) {
    const b = await page.locator(selector).boundingBox({ timeout: 200 }).catch(() => null);
    if (b) return b;
    await page.waitForTimeout(50);
  }
  throw new Error(`no box for ${selector}`);
}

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
  schemaVersion: 1, id: 'icons', name: 'Icons', rows: 2, columns: 3, buttons: [
    { id: 'i0', position: 0, label: 'Logo', icon: 'personal/icons/logo.png', commandID: 'pt-print-mix' },
    { id: 'i1', position: 1, label: 'Play', icon: 'sf:play.fill' },
    { id: 'i2', position: 2, label: 'Outside', icon: outside },
    { id: 'i3', position: 3, label: 'Up', icon: '../../../etc/hosts.png' },
    { id: 'i4', position: 4, label: 'Booth', commandID: 'e2e-booth' },
  ] }));

// A Logic deck, which waits under More decks while Pro Tools is the working app, and a deck kept off phones.
fs.writeFileSync(path.join(lib, 'personal/decks/zz-logic.json'), JSON.stringify({
  schemaVersion: 1, id: 'logic-mix', name: 'Logic mix', app: 'com.apple.logic10', rows: 1, columns: 2,
  buttons: [{ id: 'l0', position: 0, label: 'Print mix', commandID: 'pt-print-mix' }] }));
fs.writeFileSync(path.join(lib, 'personal/decks/zz-hidden.json'), JSON.stringify({
  schemaVersion: 1, id: 'hidden', name: 'Mac only', showOnPhones: false, rows: 1, columns: 1, buttons: [] }));
fs.writeFileSync(path.join(lib, 'personal/decks/zz-hidden-sub.json'), JSON.stringify({
  schemaVersion: 1, id: 'hidden-sub', name: 'Mac only too', parentID: 'hidden', rows: 1, columns: 1, buttons: [] }));

// A surface made in the designer: a group, a label, a fader and two buttons whose looks follow state the others set.
fs.mkdirSync(path.join(lib, 'personal/commands'), { recursive: true });
fs.mkdirSync(path.join(lib, 'personal/surfaces'), { recursive: true });
const cmd = (id, name, steps) => fs.writeFileSync(path.join(lib, `personal/commands/${id}.json`), JSON.stringify({ schemaVersion: 1, id, name, steps }));
cmd('e2e-level', 'Set level', [{ action: 'state.set', key: 'e2e.level', value: '{{surfaceValue127}}' }, { action: 'state.set', key: 'e2e.faded', value: 'yes' }]);
cmd('e2e-jog', 'Jog', [{ action: 'state.set', key: 'e2e.jog', value: '{{surfaceDelta127}}' }]);
cmd('e2e-jog-done', 'Jog done', [{ action: 'state.set', key: 'e2e.jogdone', value: '{{surfaceDelta127}}' }]);
cmd('e2e-bar', 'Go to bar', [{ action: 'state.set', key: 'e2e.bar', value: 'bar {{surfaceText}}' }]);
cmd('e2e-xy', 'Filter', [{ action: 'state.set', key: 'e2e.xy', value: '{{surfaceX127}}/{{surfaceY127}}' }]);
cmd('e2e-arm', 'Arm', [{ action: 'state.set', key: 'e2e.armed', value: 'yes' }]);
cmd('e2e-booth', 'Open the booth', [{ action: 'deck.show', deck: 'Vocal booth' }]);
fs.writeFileSync(path.join(lib, 'personal/surfaces/vocal.json'), JSON.stringify({
  schemaVersion: 1, id: 'vocal', name: 'Vocal booth', device: 'phone', items: [
    { id: 'g', kind: 'group', x: 16, y: 72, width: 360, height: 320, label: 'Vocal' },
    { id: 't', kind: 'label', x: 16, y: 16, width: 360, height: 40, label: 'Vocal booth · level {{e2e.level ?? 0}}' },
    { id: 'f', kind: 'fader', x: 32, y: 104, width: 72, height: 272, label: 'Level', commandID: 'e2e-level' },
    { id: 'pan', kind: 'fader', x: 120, y: 240, width: 240, height: 72, label: 'Pan', commandID: 'e2e-level', valueFormat: 'pan', touch: 'drag' },
    { id: 'arm', kind: 'button', x: 120, y: 104, width: 120, height: 120, label: 'Arm', commandID: 'e2e-arm',
      stateRules: [{ key: 'e2e.armed', equals: 'yes', color: '#B3261E', label: 'Armed' }] },
    { id: 'seen', kind: 'button', x: 256, y: 104, width: 104, height: 120, label: 'Not moved', commandID: 'util-hello',
      stateRules: [{ key: 'e2e.faded', equals: 'yes', label: 'Fader ran' }] },
    { id: 'jog', kind: 'fader', x: 16, y: 408, width: 360, height: 64, label: 'Jog', commandID: 'e2e-jog', relative: true, releaseCommandID: 'e2e-jog-done' },
    { id: 'jogged', kind: 'label', x: 16, y: 480, width: 280, height: 40, label: 'Last jog {{e2e.jog ?? none}} · drag {{e2e.jogdone ?? none}} · xy {{e2e.xy ?? none}} · {{e2e.bar ?? no bar}}' },
    { id: 'filter', kind: 'xyPad', x: 16, y: 560, width: 200, height: 152, label: 'Filter', commandID: 'e2e-xy' },
    { id: 'bar', kind: 'textField', x: 232, y: 600, width: 144, height: 80, label: 'Bar', keyboard: 'number', commandID: 'e2e-bar' },
    { id: 'logo', kind: 'image', x: 304, y: 480, width: 72, height: 72, label: 'Studio logo', icon: 'personal/icons/logo.png' },
  ] }));

// A list on a surface: Fill puts rows in state; tapping one runs the list's command with that row.
cmd('e2e-fill', 'Fill setlist', [{ action: 'state.set', key: 'e2e.songs', value: [{ title: 'Intro', number: 1 }, { title: 'Chorus', number: 2 }, { title: 'Outro', number: 3 }] }]);
cmd('e2e-song', 'Go to song', [{ action: 'state.set', key: 'e2e.song', value: '{{itemTitle}}' }, { action: 'state.set', key: 'e2e.songNumber', value: 'song {{number}} of the list' }]);
fs.writeFileSync(path.join(lib, 'personal/surfaces/setlist.json'), JSON.stringify({
  schemaVersion: 1, id: 'setlist', name: 'Vocal setlist', device: 'phone', items: [
    { id: 'fill', kind: 'button', x: 16, y: 16, width: 120, height: 56, label: 'Fill', commandID: 'e2e-fill' },
    { id: 'now', kind: 'label', x: 152, y: 16, width: 224, height: 56, label: '{{e2e.songNumber ?? no song}}' },
    { id: 'songs', kind: 'list', x: 16, y: 88, width: 360, height: 200, label: 'Songs',
      list: { stateKey: 'e2e.songs', commandID: 'e2e-song', emptyLabel: 'No songs yet', selectedKey: 'e2e.song' } },
  ] }));

const cli = path.join(repo, '.build/debug/sonicflow-cli');
const shots = process.env.SCREENSHOTS;

function serve() {
  return new Promise((resolve, reject) => {
    const proc = spawn(cli, ['--library', lib, 'serve', '--port', '0', '--bind', '127.0.0.1', '--pair', '--room', 'Room A', '--app', 'Pro Tools'],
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
    assert.deepStrictEqual(await page.$$eval('.tabs button', b => b.map(x => x.textContent)), ['Tracking', 'Editing', 'Mixing', 'Delivery', 'Stream Deck +', 'Inserts', 'Tools', 'Pedal', 'Session', 'Plug-ins', 'Tracks', 'Markers', 'Pro Tools SDK', 'Track bank', 'Track bank XL', 'All commands', 'Icons', 'Pro Tools inserts (phone)', 'Pro Tools markers and tracks (phone)', 'Pro Tools tracking (phone)', 'Vocal setlist', 'Vocal booth', 'More decks (1)']);
    // Pro Tools is the working app, so the Logic deck waits under More decks, by app; the Mac-only decks never come.
    await page.click('.tabs .more-tab');
    assert.strictEqual(await page.getAttribute('.tabs .more-tab', 'aria-expanded'), 'true');
    assert.deepStrictEqual(await page.$$eval('#more-decks .m', m => m.map(x => x.textContent)), ['Logic Pro']);
    await shot(page, 'more-decks');
    await page.click('#more-decks button:has-text("Logic mix")');
    await page.waitForSelector('.tabs button.sel:has-text("Logic mix")');
    assert.strictEqual(await page.$('#more-decks'), null);
    assert.ok(!(await page.textContent('body')).includes('Mac only'));
    assert.match(await page.textContent('header.top'), /Room A.*Connected/);
    // For the website: the pack's phone surface before anything has run, so no run result shows.
    await page.click('.tabs button:has-text("Pro Tools tracking")');
    await page.waitForSelector('main.layout .li');
    await shot(page, 'site-surface');

    // The pack's lists layout: before Refresh runs, each list says how to fill it.
    await page.click('.tabs button:has-text("Pro Tools markers and tracks")');
    await page.waitForSelector('main.layout .list .empty:has-text("No markers yet: press Refresh")');
    assert.ok(await page.$('main.layout .list .empty:has-text("No tracks yet: press Refresh")'));
    assert.ok(await page.$('main.layout button:has-text("Nudge 1 frame")'));
    await shot(page, 'surface-lists');

    // Surface presets: one inserts layout, Insert A to E chosen above it; labels and the keys' inputs follow the choice.
    await page.click('.tabs button:has-text("Pro Tools inserts")');
    await page.waitForSelector('.presets [role=radio][aria-checked=true]:has-text("Insert A")');
    assert.deepStrictEqual(await page.$$eval('.presets button', b => b.map(x => x.textContent)), ['Insert A', 'Insert B', 'Insert C', 'Insert D', 'Insert E']);
    assert.ok(await page.$('main.layout .li:has-text("Insert A on the selected track")'));
    await page.click('.presets button:has-text("Insert C")');
    await page.waitForSelector('main.layout button:has-text("Bypass C")');
    await page.waitForSelector('.presets [role=radio][aria-checked=true]:has-text("Insert C")');
    await shot(page, 'surface-presets');
    await page.click('main.layout button:has-text("Bypass C")');
    assert.match(await (await page.waitForSelector('.toast')).textContent(), /Bypass insert: .*only works in the Mac app/);
    await page.waitForSelector('.toast', { state: 'detached', timeout: 10000 });

    // All commands: a key per kind of command opens its sub-decks, which aren't tabs; More pages on, Back goes up.
    const tabNames = () => page.$$eval('.tabs button', b => b.map(x => x.textContent));
    await page.click('.tabs button:has-text("All commands")');
    await page.click('.grid button:has-text("Editing (")');
    await page.waitForSelector('.tabs button:has-text("Editing 1 of 5")');
    assert.deepStrictEqual(await tabNames(), ['Back', 'Editing 1 of 5']);
    assert.strictEqual(await page.$$eval('.grid button:not(.empty)', b => b.length), 14, '13 commands and More; phones show Back as a tab');
    await page.click('.grid button:has-text("More")');
    await page.waitForSelector('.tabs button:has-text("Editing 2 of 5")');
    await page.click('.tabs button:has-text("Back")');
    await page.waitForSelector('.grid button:has-text("Mixing (")');
    assert.ok((await tabNames()).includes('Tracking'), 'back on a top-level deck, the tabs are back');

    await page.click('.tabs button:has-text("Mixing")');
    assert.strictEqual(await page.$$eval('.grid button:not(.empty)', b => b.length), 12);
    await shot(page, 'deck');

    // Pro Tools steps are Mac only, so on Linux the press fails and the surface says why.
    await page.click('.grid button:has-text("Print mix")');
    assert.match(await (await page.waitForSelector('.toast')).textContent(), /Print mix: .*only works in the Mac app/);
    // The failed key gets a red outline from the snapshot, as on a Stream Deck, not only a toast.
    await page.waitForSelector('.grid button.failed:has-text("Print mix")');
    await shot(page, 'deck-failed');

    // The focus stays on a key when the Mac's answer redraws the page, for keyboards and screen readers.
    await page.focus('.grid button:has-text("Print mix")');
    await page.keyboard.press('Enter');
    await page.waitForSelector('.grid button.flash-er:has-text("Print mix")');
    assert.match(await page.evaluate(() => document.activeElement.textContent), /Print mix/);
    // A screen reader hears why it stopped, in a line of its own rather than the whole page.
    await page.waitForFunction(() => /Print mix: /.test(document.querySelector('#say-now').textContent));
    // A transport key shows how it ended, too.
    await page.click('.transport [aria-label="Play"]');
    await page.waitForSelector('.transport .flash-er[aria-label="Play"], .transport .flash-ok[aria-label="Play"]');

    await page.click('.tabs button:has-text("Icons")');
    await page.waitForSelector('.grid button:has-text("Logo") img.ic');
    assert.match(await page.getAttribute('.grid button:has-text("Logo") img.ic', 'src'), /^data:image\/png;base64,/);
    assert.strictEqual(await page.textContent('.grid button:has-text("Play") .ic'), '▶');
    assert.strictEqual(await page.$$eval('.grid button:has-text("Outside") .ic, .grid button:has-text("Up") .ic', e => e.length), 0, 'files outside the library are not served');
    assert.ok(await page.$('.grid button.failed:has-text("Logo")'), 'a key on another deck that runs the failed command is outlined too');
    await shot(page, 'icons');
    // A Show deck step can name a designed surface: the phone switches to it.
    await page.click('.grid button:has-text("Booth")');
    await page.waitForSelector('main.layout[aria-label="Vocal booth"]');

    // A pack's own surface: the Pro Tools tracking layout, eight big keys under a title.
    await page.click('.tabs button:has-text("Pro Tools tracking")');
    await page.waitForSelector('main.layout .li');
    assert.strictEqual(await page.$$eval('main.layout .li', e => e.length), 10);
    assert.ok(await page.$('main.layout .li:has-text("Loop on")'));
    await shot(page, 'pack-surface');
    // Its Mixing deck key shows that deck on the phone and runs nothing.
    await page.click('main.layout .li:has-text("Mixing deck")');
    await page.waitForSelector('.grid button:has-text("Print stems")');
    assert.strictEqual(await page.getAttribute('.tabs button:has-text("Mixing")', 'aria-selected'), 'true');

    // The designed surface: items where the designer put them, scaled to this screen.
    await page.click('.tabs button:has-text("Vocal booth")');
    await page.waitForSelector('main.layout .fader');
    assert.strictEqual(await page.$$eval('main.layout .li', e => e.length), 11);
    // An image item shows the library picture, sent by the Mac, and names it for screen readers.
    assert.ok(await page.$('main.layout .image[role=img][aria-label="Studio logo"] img.ic[src^="data:image/"]'));
    const box = await steadyBox(page, 'main.layout .canvas');
    const main = await steadyBox(page, 'main.layout');
    assert.ok(box.width <= main.width + 1 && box.height <= main.height + 1, 'the layout fits the screen');
    assert.ok(await page.$('main.layout .li:has-text("Vocal booth · level 0")'), 'a label shows its fallback before the key is set');
    await page.click('main.layout button:has-text("Arm")');
    await page.waitForSelector('main.layout button[aria-pressed=true]:has-text("Armed")');
    // Drag the fader to the top: the Mac remembers the value and runs the fader's command.
    const track = await steadyBox(page, 'main.layout .fader[aria-label="Level"] .track');
    await page.mouse.move(track.x + track.width / 2, track.y + track.height - 2);
    await page.mouse.down();
    await page.mouse.move(track.x + track.width / 2, track.y + track.height / 2, { steps: 5 });
    await page.mouse.move(track.x + track.width / 2, track.y - 20, { steps: 5 });
    await page.mouse.up();
    await page.waitForSelector('main.layout button:has-text("Fader ran")');
    await page.waitForSelector('main.layout .li:has-text("level 127")');
    assert.strictEqual(await page.getAttribute('main.layout .fader', 'aria-valuenow'), '100');
    await page.focus('main.layout .fader');
    await page.keyboard.press('Home');
    assert.strictEqual(await page.getAttribute('main.layout .fader', 'aria-valuenow'), '0');
    await shot(page, 'designed-surface');
    await page.keyboard.press('End');
    await page.waitForTimeout(300);
    await page.reload();
    await page.waitForSelector('main.layout .fader');
    assert.strictEqual(await page.getAttribute('main.layout .fader', 'aria-valuenow'), '100', 'the Mac keeps the fader where it was left');
    // Two faders moved within one throttle window each keep their own last value.
    await page.evaluate(() => {
      const key = (label, k) => document.querySelector(`main.layout .fader[aria-label="${label}"]`).dispatchEvent(new KeyboardEvent('keydown', { key: k, bubbles: true }));
      key('Level', 'Home'); key('Level', 'ArrowUp'); key('Pan', 'End');
    });
    const level = await page.getAttribute('main.layout .fader[aria-label="Level"]', 'aria-valuenow');
    await page.waitForTimeout(300);
    await page.reload();
    await page.waitForSelector('main.layout .fader[aria-label="Pan"]');
    assert.strictEqual(await page.getAttribute('main.layout .fader[aria-label="Level"]', 'aria-valuenow'), level, 'the first fader\'s last move was sent');
    assert.strictEqual(await page.getAttribute('main.layout .fader[aria-label="Pan"]', 'aria-valuenow'), '100');
    assert.strictEqual(await page.textContent('main.layout .fader[aria-label="Pan"] .val'), 'R100', 'a pan fader reads L to R');
    assert.strictEqual(await page.getAttribute('main.layout .fader[aria-label="Pan"]', 'aria-valuetext'), 'R100');
    assert.match(await page.textContent('main.layout .fader[aria-label="Level"] .val'), /^\d+%$/);
    // A drag-mode fader: a touch at the far left leaves it at R100; it then moves by as much as the finger does.
    const pt = await steadyBox(page, 'main.layout .fader[aria-label="Pan"] .track');
    const travel = pt.width - 22;
    await page.mouse.move(pt.x + 11, pt.y + pt.height / 2);
    await page.mouse.down();
    assert.strictEqual(await page.getAttribute('main.layout .fader[aria-label="Pan"]', 'aria-valuenow'), '100', 'a touch does not jump');
    await page.mouse.move(pt.x + 11 + travel * 0.25, pt.y + pt.height / 2, { steps: 3 });
    assert.strictEqual(await page.getAttribute('main.layout .fader[aria-label="Pan"]', 'aria-valuenow'), '100', 'moving right past the top stays at the top');
    await page.mouse.move(pt.x + 11 - travel * 0.25, pt.y + pt.height / 2, { steps: 3 });
    // The surface is scaled to fit the phone, so a quarter of the track in points is about 25, not exactly.
    const panned = Number(await page.getAttribute('main.layout .fader[aria-label="Pan"]', 'aria-valuenow'));
    assert.ok(panned >= 70 && panned <= 80, `moved down by about a quarter, got ${panned}`);
    await page.mouse.up();
    // A relative fader starts in the middle, sends how far it moved, and springs back when let go.
    const jog = '.fader[aria-label="Jog"]';
    assert.strictEqual(await page.getAttribute(`main.layout ${jog}`, 'aria-valuenow'), '50');
    assert.ok(await page.$('main.layout .li:has-text("Last jog none")'));
    const jt = await steadyBox(page, `main.layout ${jog} .track`);
    await page.mouse.move(jt.x + jt.width / 2, jt.y + jt.height / 2);
    await page.mouse.down();
    await page.mouse.move(jt.x + jt.width * 0.6, jt.y + jt.height / 2, { steps: 2 });
    await page.mouse.move(jt.x + jt.width * 0.75, jt.y + jt.height / 2, { steps: 2 });
    await page.waitForSelector('main.layout .li:has-text("Last jog")');
    await page.mouse.up();
    await page.waitForFunction(() => /Last jog [1-9]/.test(document.querySelector('main.layout').textContent));
    // Letting go runs the release command once, with how far the whole drag went: a quarter of the box, which is a
    // little more of the thumb's travel, so about 40 steps.
    await page.waitForFunction(() => /drag ([3-4]\d)\b/.test(document.querySelector('main.layout').textContent));
    assert.strictEqual(await page.getAttribute(`main.layout ${jog}`, 'aria-valuenow'), '50', 'it springs back');
    // An XY pad: drag the point to the top right; the command gets both values and the Mac keeps the point.
    const pad = await steadyBox(page, 'main.layout .xy .pad');
    await page.mouse.move(pad.x + pad.width / 2, pad.y + pad.height / 2);
    await page.mouse.down();
    await page.mouse.move(pad.x + pad.width + 20, pad.y - 20, { steps: 4 });
    await page.mouse.up();
    await page.waitForSelector('main.layout .li:has-text("xy 127/127")');
    assert.strictEqual(await page.textContent('main.layout .xy .val'), '100 · 100');
    // A text field: digits only on a number keyboard; Go sends the text, and the box empties.
    const bar = 'main.layout .textfield input';
    await page.fill(bar, '');
    await page.type(bar, '1a2');
    assert.strictEqual(await page.inputValue(bar), '12', 'a number field drops letters');
    assert.strictEqual(await page.getAttribute(bar, 'inputmode'), 'numeric');
    await page.press(bar, 'Enter');
    await page.waitForSelector('main.layout .li:has-text("bar 12")');
    assert.strictEqual(await page.inputValue(bar), '');
    // Let the drag's last moves land first: moves within one throttle window add up.
    await page.waitForTimeout(300);
    await page.focus(`main.layout ${jog}`);
    await page.keyboard.press('ArrowLeft');
    await page.waitForFunction(() => /Last jog -[1-9]/.test(document.querySelector('main.layout').textContent));
    // A list: empty until Fill runs, then a row per song; a tap runs Go to song with that row, and lights it.
    await page.click('.tabs button:has-text("Vocal setlist")');
    await page.waitForSelector('main.layout .list:has-text("No songs yet")');
    await page.click('main.layout button:has-text("Fill")');
    await page.waitForSelector('main.layout .list .row:has-text("Outro")');
    assert.deepStrictEqual(await page.$$eval('main.layout .list .row', (r) => r.map((x) => x.textContent)), ['Intro', 'Chorus', 'Outro']);
    await page.click('main.layout .list .row:has-text("Chorus")');
    await page.waitForSelector('main.layout .li:has-text("song 2 of the list")');
    await page.waitForSelector('main.layout .list .row.on:has-text("Chorus")');
    assert.strictEqual(await page.getAttribute('main.layout .list .row.on', 'aria-current'), 'true');
    await shot(page, 'surface-list');
    await page.click('.tabs button:has-text("Vocal booth")');
    // The designer's QR link opens straight to the surface.
    await page.click('.tabs button:has-text("Tracking")');
    await page.waitForSelector('.grid button');
    await page.goto(base + '#surface=vocal');
    await page.reload();
    await page.waitForSelector('main.layout .fader');

    await page.click('nav.bottom button:has-text("Search")');
    await page.fill('#q', 'hello');
    await page.waitForSelector('.results .row');
    await page.click('.results .row button:has-text("Run")');
    await page.waitForSelector('.results .row.flash-ok .tile');
    assert.strictEqual(await page.$('.toast'), null, 'the row says it runs, with no message over the results');
    assert.strictEqual(await page.$('.run.running'), null, 'the light stops when the command ends');
    await shot(page, 'search');

    // With the Mac out of reach, a pressed key lights up among the gray ones, with a cross that can be seen.
    await page.click('nav.bottom button:has-text("Deck")');
    await page.evaluate(() => { document.querySelector('main').parentElement.classList.add('away'); });
    const seen = (sel) => page.waitForFunction((s) => getComputedStyle(document.querySelector(s)).opacity === '0.85', sel);
    await seen('main.layout .fader');
    await page.evaluate(() => document.querySelector('main.layout .key').classList.add('flash-er'));
    assert.strictEqual(await page.$eval('main.layout .key', (e) => { e.style.transition = 'none'; return getComputedStyle(e).opacity; }), '1');

    await page.click('nav.bottom button:has-text("Mixer")');
    await page.waitForSelector('text=No mixer connection yet');
    await shot(page, 'mixer');

    await page.reload();
    await page.waitForSelector('main.layout .fader'); // the tab chosen last time stays chosen

    // The Mac's own deck window (#mac) has no Macs tab.
    await page.goto(base + '#mac');
    await page.reload();
    await page.waitForSelector('nav.bottom button:has-text("Deck")');
    assert.deepStrictEqual(await page.$$eval('nav.bottom button', b => b.map(x => x.textContent)), ['Deck', 'Mixer', 'Search']);
    // Signed out there, it says to reopen the window rather than asking for a code.
    await page.evaluate(() => localStorage.setItem('sf.token', 'bogus'));
    await page.reload();
    await page.waitForSelector('text=Run > Deck Window');
    assert.strictEqual(await page.$('#pc'), null);

    // Revoked or unknown tokens go back to pairing.
    await page.goto(base);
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
