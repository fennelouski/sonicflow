// End-to-end check of OSC feedback: a stand-in for Ableton Live with AbletonOSC talks to the real server,
// and the Live over OSC phone surface follows what it reports and sends what the phone does.
// Run from the repo root after `swift build` and `npm run build` in Surfaces:
//   node Tests/Surface/e2e-osc.js        (SCREENSHOTS=dir to save a screenshot)
// The stand-in answers as AbletonOSC's README describes; it hasn't been compared with a real Live.
const { chromium } = require('playwright');
const { spawn } = require('child_process');
const dgram = require('dgram');
const fs = require('fs'), os = require('os'), path = require('path');
const assert = require('assert');

// --- OSC, just enough for AbletonOSC's messages: i, f, s, T and F.
const pad = (b) => Buffer.concat([b, Buffer.alloc(4 - (b.length % 4))]);
const oscString = (s) => pad(Buffer.from(s, 'utf8'));
function encode(address, args) {
  let types = ',';
  const parts = [];
  for (const a of args) {
    if (a === true) types += 'T';
    else if (a === false) types += 'F';
    else if (typeof a === 'string') { types += 's'; parts.push(oscString(a)); }
    else if (a && a.f !== undefined) { types += 'f'; const b = Buffer.alloc(4); b.writeFloatBE(a.f); parts.push(b); }
    else { types += 'i'; const b = Buffer.alloc(4); b.writeInt32BE(a); parts.push(b); }
  }
  return Buffer.concat([oscString(address), oscString(types), ...parts]);
}
function decode(buf) {
  let at = 0;
  const str = () => { const end = buf.indexOf(0, at); const s = buf.toString('utf8', at, end); at = (end + 4) & ~3; return s; };
  const address = str(), types = str().slice(1), args = [];
  for (const t of types) {
    if (t === 'i') { args.push(buf.readInt32BE(at)); at += 4; }
    else if (t === 'f') { args.push(buf.readFloatBE(at)); at += 4; }
    else if (t === 's') args.push(str());
    else if (t === 'T') args.push(true);
    else if (t === 'F') args.push(false);
  }
  return { address, types, args };
}

const freeUDPPort = () => new Promise((resolve) => {
  const s = dgram.createSocket('udp4');
  s.bind(0, '127.0.0.1', () => { const p = s.address().port; s.close(() => resolve(p)); });
});

const repo = path.resolve(__dirname, '../..');
const cli = path.join(repo, '.build/debug/sonicflow-cli');
const shots = process.env.SCREENSHOTS;

(async () => {
  // The stand-in listens where the pack sends (Live's 11000); the server listens where Live replies (11001).
  const live = dgram.createSocket('udp4');
  const heard = [];
  live.on('message', (m) => heard.push(decode(m)));
  await new Promise((r) => live.bind(0, '127.0.0.1', r));
  const livePort = live.address().port;
  const replyPort = await freeUDPPort();

  const lib = fs.mkdtempSync(path.join(os.tmpdir(), 'sonicflow-e2e-osc-'));
  const pack = path.join(lib, 'personal/packs/ableton-live-osc');
  fs.mkdirSync(path.dirname(pack), { recursive: true });
  fs.cpSync(path.join(repo, 'Packs/ableton-live-osc'), pack, { recursive: true });
  // The same pack on free ports, so the test can run beside anything else.
  const walk = (d) => fs.readdirSync(d, { withFileTypes: true }).flatMap((e) => e.isDirectory() ? walk(path.join(d, e.name)) : [path.join(d, e.name)]);
  for (const f of walk(pack).filter((f) => f.endsWith('.json'))) {
    const s = fs.readFileSync(f, 'utf8').replace(/: 11000\b/g, `: ${livePort}`).replace(/: 11001\b/g, `: ${replyPort}`);
    fs.writeFileSync(f, s);
  }

  const proc = spawn(cli, ['--library', lib, 'serve', '--port', '0', '--bind', '127.0.0.1', '--pair', '--room', 'Live room'],
    { env: { ...process.env, SONICFLOW_SURFACE_ROOT: path.join(repo, 'Surfaces/dist') } });
  let out = '';
  const { port, code } = await new Promise((resolve, reject) => {
    proc.stdout.on('data', (d) => {
      out += d;
      const port = /127\.0\.0\.1:(\d+)/.exec(out), code = /Pairing code: (\d{6})/.exec(out);
      if (port && code) resolve({ port: port[1], code: code[1] });
    });
    proc.stderr.on('data', (d) => { out += d; });
    proc.on('exit', (c) => reject(new Error('server exited ' + c + '\n' + out)));
  });
  const tell = (address, ...args) => live.send(encode(address, args), replyPort, '127.0.0.1');
  const waitHeard = async (what, test) => {
    for (let i = 0; i < 100; i++) {
      const m = heard.find(test);
      if (m) return m;
      await new Promise((r) => setTimeout(r, 50));
    }
    throw new Error(`the stand-in never heard ${what}; it heard ${heard.map((m) => m.address).join(', ') || 'nothing'}\n${out}`);
  };

  const browser = await chromium.launch();
  try {
    // On start, the server asks Live to report what the surface shows.
    const listen = await waitHeard('a volume subscription', (m) => m.address === '/live/track/start_listen/volume');
    assert.deepStrictEqual([listen.types, listen.args], ['i', [0]], 'track indexes go out as integers');
    assert.ok(heard.some((m) => m.address === '/live/song/start_listen/is_playing'));

    const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: Number(process.env.SCALE || 1) });
    const page = await ctx.newPage();
    const errors = [];
    page.on('pageerror', (e) => errors.push(String(e)));
    await page.goto(`http://127.0.0.1:${port}/`);
    await page.fill('#pc', code);
    await page.click('button[type=submit]:has-text("Pair")');
    await page.waitForSelector('.tabs button');
    await page.click('.tabs button:has-text("Live over OSC (phone)")');
    await page.waitForSelector('main.layout .fader');

    // A long word on a narrow key gets a smaller font rather than breaking over two lines.
    const lines = await page.$eval('main.layout button:has-text("Metronome")', (b) => {
      const text = [...b.childNodes].find((n) => n.nodeType === 3 && n.textContent.includes('Metronome'));
      const r = document.createRange(); r.selectNodeContents(text);
      return new Set([...r.getClientRects()].map((x) => Math.round(x.top))).size;
    });
    assert.strictEqual(lines, 1, '"Metronome" sits on one line');

    // Live reports track 1 at 85% and the transport playing: the fader moves and Play lights.
    tell('/live/track/get/volume', 0, { f: 0.85 });
    tell('/live/song/get/is_playing', true);
    const t1 = 'main.layout .fader[aria-label="Track 1"]';
    await page.waitForFunction((s) => document.querySelector(s)?.getAttribute('aria-valuenow') === '85', t1);
    const playLit = async () => page.$eval('main.layout button:has-text("Play")', (b) => getComputedStyle(b).backgroundColor);
    const lit = await playLit();
    assert.notStrictEqual(lit, await page.$eval('main.layout button:has-text("Stop")', (b) => getComputedStyle(b).backgroundColor), 'Play is lit');

    // Live stops: Play goes back to how Stop looks.
    tell('/live/song/get/is_playing', false);
    await page.waitForFunction(() => {
      const bg = (t) => getComputedStyle([...document.querySelectorAll('main.layout button')].find((b) => b.textContent.includes(t))).backgroundColor;
      return bg('Play') === bg('Stop');
    });

    // Moving track 2 on the phone tells Live track index 1, as a float.
    await page.focus('main.layout .fader[aria-label="Track 2"]');
    await page.keyboard.press('ArrowUp');
    const set = await waitHeard('a volume change', (m) => m.address === '/live/track/set/volume');
    assert.strictEqual(set.types, 'if');
    assert.strictEqual(set.args[0], 1, 'Track 2 is index 1');
    assert.ok(set.args[1] > 0 && set.args[1] <= 1, `a volume from 0 to 1, not ${set.args[1]}`);

    // Tracks: the server asks for Live's track names; a key per name selects that track by index, and More pages on.
    await waitHeard('a track names request', (m) => m.address === '/live/song/get/track_names');
    tell('/live/song/get/track_names', 'Drums', 'Bass', 'Vox');
    await page.click('.tabs button:has-text("Tracks")');
    await page.waitForSelector('.grid button:has-text("Bass")');
    assert.deepStrictEqual(await page.$$eval('.grid button:not(.empty)', (b) => b.map((x) => x.textContent.trim())), ['↻Refresh', '♫Drums', '♫Bass', '♫Vox']);
    await page.click('.grid button:has-text("Bass")');
    const chose = await waitHeard('a track selection', (m) => m.address === '/live/view/set/selected_track');
    assert.deepStrictEqual([chose.types, chose.args], ['i', [1]], 'Bass is track index 1');
    // Live says Vox (index 2) is selected: its key lights, the others don't.
    const vox = () => page.$eval('.grid button:has-text("Vox")', (b) => getComputedStyle(b).backgroundColor);
    const plain = await vox();
    tell('/live/view/get/selected_track', 2);
    await page.waitForFunction((was) => getComputedStyle([...document.querySelectorAll('.grid button')].find((b) => b.textContent.includes('Vox'))).backgroundColor !== was, plain);
    assert.strictEqual(await page.$eval('.grid button:has-text("Drums")', (b) => getComputedStyle(b).backgroundColor), plain, 'only the selected track lights');
    assert.ok(heard.some((m) => m.address === '/live/view/start_listen/selected_track'), 'the server asks Live to say which track is selected');
    tell('/live/song/get/track_names', ...Array.from({ length: 16 }, (_, i) => `Track ${i + 1}`));
    await page.waitForSelector('.grid button:has-text("More 1/2")');
    assert.ok(await page.$('.grid button:has-text("Track 13")'));
    assert.ok(!(await page.$('.grid button:has-text("Track 14")')), '13 tracks and More on the first page');
    await page.click('.grid button:has-text("More 1/2")');
    await page.waitForSelector('.grid button:has-text("More 2/2")');
    assert.deepStrictEqual(await page.$$eval('.grid button:not(.empty)', (b) => b.map((x) => x.textContent.trim())), ['↻Refresh', '♫Track 14', '♫Track 15', '♫Track 16', '›More 2/2'], 'More shows its chevron');
    if (shots) await page.screenshot({ path: path.join(shots, 'live-tracks.png') });

    // Markers: cue points come back as name, time pairs; a key per marker jumps to it by index from 0.
    await waitHeard('a markers request', (m) => m.address === '/live/song/get/cue_points');
    tell('/live/song/get/cue_points', 'Intro', { f: 0 }, 'Verse', { f: 16 }, 'Chorus', { f: 48 });
    await page.click('.tabs button:has-text("Markers")');
    await page.waitForSelector('.grid button:has-text("Chorus")');
    assert.deepStrictEqual(await page.$$eval('.grid button:not(.empty)', (b) => b.map((x) => x.textContent.trim())),
      ['‹Previous', '›Next', '⚑Add or delete', '↻Refresh', '⚑Intro', '⚑Verse', '⚑Chorus'], 'icons show as glyphs before the labels');
    await page.click('.grid button:has-text("Chorus")');
    const jump = await waitHeard('a marker jump', (m) => m.address === '/live/song/cue_point/jump');
    assert.deepStrictEqual([jump.types, jump.args], ['i', [2]], 'Chorus is cue point index 2');
    const asked = heard.filter((m) => m.address === '/live/song/get/cue_points').length;
    await page.click('.grid button:has-text("Add or delete")');
    await waitHeard('add or delete', (m) => m.address === '/live/song/cue_point/add_or_delete');
    for (let i = 0; i < 100 && heard.filter((m) => m.address === '/live/song/get/cue_points').length === asked; i++) await new Promise((r) => setTimeout(r, 50));
    assert.ok(heard.filter((m) => m.address === '/live/song/get/cue_points').length > asked, 'adding a marker asks for the list again');
    if (shots) await page.screenshot({ path: path.join(shots, 'live-markers.png') });

    // The lists layout: the same markers and tracks as scrolling rows; Live's selected track (index 2) is the lit row.
    await page.click('.tabs button:has-text("Live markers and tracks")');
    await page.waitForSelector('main.layout .list button.row:has-text("Verse")');
    assert.deepStrictEqual(await page.$$eval('main.layout .list', (l) => [...l[0].querySelectorAll('button.row .rt')].map((x) => x.textContent)), ['Intro', 'Verse', 'Chorus']);
    assert.strictEqual(await page.$$eval('main.layout .list button.row', (r) => r.length), 19, '3 markers and 16 tracks');
    assert.deepStrictEqual(await page.$$eval('main.layout .list button.row[aria-current=true] .rt', (r) => r.map((x) => x.textContent)), ['Track 3']);
    // For the website: both lists filled, before a tap scrolls one.
    if (shots) await page.screenshot({ path: path.join(shots, 'site-lists.png') });
    await page.click('main.layout .list button.row:has-text("Verse")');
    const rowJump = await waitHeard('a marker row', (m) => m.address === '/live/song/cue_point/jump' && m.args[0] === 1);
    assert.deepStrictEqual(rowJump.types, 'i');
    await page.click('main.layout .list button.row:has-text("Track 5")');
    await waitHeard('a track row', (m) => m.address === '/live/view/set/selected_track' && m.args[0] === 4);
    if (shots) await page.screenshot({ path: path.join(shots, 'live-lists.png') });

    // Live restarting says so, and the server subscribes again.
    const before = heard.filter((m) => m.address === '/live/track/start_listen/volume').length;
    tell('/live/startup');
    for (let i = 0; i < 100 && heard.filter((m) => m.address === '/live/track/start_listen/volume').length === before; i++) await new Promise((r) => setTimeout(r, 50));
    assert.ok(heard.filter((m) => m.address === '/live/track/start_listen/volume').length > before, 'subscribed again after /live/startup');

    if (shots) await page.screenshot({ path: path.join(shots, 'live-osc.png') });
    assert.deepStrictEqual(errors, [], JSON.stringify(errors));
    console.log('OSC e2e passed');
  } finally {
    await browser.close();
    proc.kill();
    live.close();
    fs.rmSync(lib, { recursive: true, force: true });
  }
})().catch((e) => { console.error(e); process.exit(1); });
