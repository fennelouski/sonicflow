// Runs the script prelude in Node with a fake native bridge and checks the steps scripts produce.
// node Tests/ScriptAPI/prelude.test.js
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const swift = fs.readFileSync(path.join(__dirname, '../../ScriptAPI/Prelude.swift'), 'utf8');
const prelude = /#"""\n([\s\S]*?)\n"""#/.exec(swift)[1];
// The wrapper JSRunner puts around a script, read from its Swift source so the two can't drift.
const runnerSwift = fs.readFileSync(path.join(__dirname, '../../ScriptAPI/JSRunner.swift'), 'utf8');
const wrapLiteral = /static func wrap\(_ source: String\) -> String \{\s*"((?:[^"\\]|\\.)*)"/.exec(runnerSwift)[1];
const wrap = (source) => wrapLiteral.split('\\(source)').map((part) =>
  part.replace(/\\n/g, '\n').replace(/\\"/g, '"')).join(source);

async function runScript(source, results = {}) {
  const calls = [], logs = [], vars = {}, lines = [], logLines = [];
  const sandbox = {
    __native: (action, params, line) => {
      calls.push({ action, ...JSON.parse(params) });
      lines.push(line);
      if (results[action] instanceof Error) return Promise.reject(results[action]);
      return Promise.resolve(JSON.stringify(results[action] ?? true));
    },
    __nativeSync: (action, params, line) => {
      const p = JSON.parse(params);
      calls.push({ action, ...p });
      lines.push(line);
      const r = typeof results[action] === 'function' ? results[action](p) : results[action];
      if (r instanceof Error) return JSON.stringify({ ok: false, error: r.message });
      return JSON.stringify({ ok: true, value: r ?? true });
    },
    __log: (level, m, line) => { logs.push(`${level}: ${m}`); logLines.push(line); },
    __getVar: (k) => (k in vars ? JSON.stringify(vars[k]) : ''),
    __setVar: (k, v) => { vars[k] = JSON.parse(v); },
  };
  vm.createContext(sandbox);
  vm.runInContext(prelude, sandbox);
  vm.runInContext('var input = {"trackName":"Lead Vox"};', sandbox);
  sandbox.__src = wrap(source);
  await vm.runInContext('(new Function(__src))()', sandbox);
  return { calls, logs, vars, lines, logLines };
}

(async () => {
  // Each call carries the script line that made it, through awaits and helper functions, for the editor's gutter.
  {
    const { lines } = await runScript(
      'await keys.press("cmd+s");\n' +
      '\n' +
      'const save = async () => {\n' +
      '  await keys.press("cmd+shift+s");\n' +
      '};\n' +
      'await save();\n' +
      'for (const n of [1, 2]) await keys.type("x" + n);');
    assert.deepStrictEqual(lines, [1, 4, 7, 7]);
    const logged = await runScript('log("a");\n\nlog.warn("b");');
    assert.deepStrictEqual(logged.logLines, [1, 3]);
  }

  // The PRD's example script.
  const { calls, logs } = await runScript(`
    const pt = app("com.avid.ProTools");
    await pt.activate();
    await pt.menu("Track", "New...").click();
    const dialog = await pt.window("New Tracks").wait({ timeoutMs: 3000 });
    await dialog.popUp("Track Format").set("Mono");
    await dialog.button("Create").click();
    await keys.type(input.trackName);
    log.info("Created track");
  `);
  assert.deepStrictEqual(calls, [
    { action: 'app.activate', app: 'com.avid.ProTools' },
    { action: 'menu.click', app: 'com.avid.ProTools', path: ['Track', 'New...'] },
    { action: 'wait.window', app: 'com.avid.ProTools', title: 'New Tracks', timeoutMs: 3000 },
    { action: 'ui.setValue', app: 'com.avid.ProTools', target: { window: 'New Tracks', role: 'popUpButton', label: 'Track Format' }, value: 'Mono' },
    { action: 'ui.click', app: 'com.avid.ProTools', target: { window: 'New Tracks', role: 'button', label: 'Create' } },
    { action: 'keys.type', text: 'Lead Vox' },
  ]);
  assert.deepStrictEqual(logs, ['info: Created track']);

  // Return values, variables, and catching a failed step.
  const r = await runScript(`
    const names = await files.list("~/Bounces", "*.wav");
    vars.set("count", names.length);
    try { await app("com.apple.Logic").button("Nope").click(); } catch (e) { log.warn(e.message); }
    if (!(await confirm("Go on?"))) log.info("declined");
  `, { 'files.list': ['a.wav', 'b.wav'], 'ui.click': new Error("It was looking for the Nope button and didn't find it."), 'input.confirm': new Error('cancelled') });
  assert.strictEqual(r.vars.count, 2);
  assert.deepStrictEqual(r.logs, ["warn: It was looking for the Nope button and didn't find it.", 'info: declined']);
  assert.deepStrictEqual(r.calls[1].target, { role: 'button', label: 'Nope' }, 'app-level controls have no window');

  // Show deck, on every Stream Deck or one by name.
  const d = await runScript('await showDeck("Mixing"); await showDeck("pt-mix", "Left XL");');
  assert.deepStrictEqual(d.calls, [{ action: 'deck.show', deck: 'Mixing' }, { action: 'deck.show', deck: 'pt-mix', device: 'Left XL' }]);

  // proTools: the selection and counters, and a loop over the selected clips, against a simulated Edit window.
  const sim = (clips, sel, mode = 'Min:Secs') => {
    let field = null, typed = '';
    const names = { 'Edit Selection Start': 'start', 'Edit Selection End': 'end', 'Edit Selection Length': 'length' };
    return {
      'menu.isChecked': (p) => p.path[2] === mode,
      'menu.click': (p) => { mode = p.path[2]; return true; },
      'ui.getValue': (p) => names[p.target.label] === 'length' ? ` ${sel.end - sel.start} ` : names[p.target.label] ? String(sel[names[p.target.label]]) : '1:02.000',
      'ui.click': (p) => { field = names[p.target.label]; typed = ''; return true; },
      'keys.type': (p) => { typed += p.text; return true; },
      'keys.press': (p) => {
        if (p.key === 'return' && field) { const v = Number(typed); if (field === 'length') sel.end = sel.start + v; else { sel[field] = v; if (sel.end < sel.start) sel.end = sel.start; } field = null; }
        if (p.key === 'ctrl+tab') { const next = clips.find(([a]) => sel.start === sel.end ? a >= sel.start : a > sel.start); if (next) { sel.start = next[0]; sel.end = next[1]; } }
        return true;
      },
      get mode() { return mode; },
    };
  };
  const tl = sim([[0, 1000], [1500, 3000], [3000, 3010], [4000, 5000], [6000, 7000]], { start: 0, end: 4500 });
  const pt = await runScript(`
    const s = proTools.selectionInSamples();
    log(s.start, s.end, s.length, proTools.selection().length);
    const n = await proTools.forEachSelectedClip(async (c) => { log(c.index, c.start, c.end); await wait(1); }, { minimumLength: 100 });
    log("clips", n);
    log(await proTools.withCounter("Timecode", async () => proTools.counterMode()));
    proTools.setSelectionInSamples({ start: 10, length: 20 });
  `, tl);
  assert.deepStrictEqual(pt.logs, ['info: 0 4500 4500 4500', 'info: 0 0 1000', 'info: 1 1500 3000', 'info: 2 4000 5000', 'info: clips 3', 'info: Timecode']);
  assert.strictEqual(tl.mode, 'Min:Secs', 'the counter goes back to the mode it was in');
  assert.deepStrictEqual(pt.calls.filter((c) => c.action === 'keys.type').slice(-2).map((c) => c.text), ['10', '20']);
  await assert.rejects(runScript('proTools.setCounterMode("Beats");', sim([], { start: 0, end: 0 })), /no mode "Beats"/);
  await assert.rejects(runScript('await proTools.forEachSelectedClip(() => {});', sim([], { start: 5, end: 5 })), /Select the clips first/);
  await assert.rejects(runScript('proTools.setSelectionInSamples({ start: -1 });', sim([], { start: 0, end: 0 })), /whole number/);
  const thrown = sim([[0, 10]], { start: 0, end: 100 }, 'Bars|Beats');
  await assert.rejects(runScript('await proTools.forEachSelectedClip(() => { throw new Error("inside"); });', thrown), /inside/);
  assert.strictEqual(thrown.mode, 'Bars|Beats', 'the mode is put back after an error too');

  // Several tracks: an Edit window whose Control-Tab steps through the first selected track's clips.
  const tracks = (byTrack, selected, sel) => {
    let field = null, typed = '';
    const names = { 'Edit Selection Start': 'start', 'Edit Selection End': 'end', 'Edit Selection Length': 'length' };
    const sim = {
      sel, get selected() { return selected; },
      'menu.isChecked': (p) => p.path[2] === 'Samples',
      'ui.list': () => selected.map((n) => ({ title: `Selected. ${n}` })),
      'ui.getValue': (p) => (names[p.target.label] === 'length' ? String(sel.end - sel.start) : String(sel[names[p.target.label]])),
      'ui.click': (p) => {
        if (p.target.within) {
          const name = p.target.within.replace(/ - \* Track$/, '');
          selected = p.modifiers === 'cmd' ? [...selected, name] : [name];
          return true;
        }
        field = names[p.target.label]; typed = ''; return true;
      },
      'keys.type': (p) => { typed += p.text; return true; },
      'keys.press': (p) => {
        if (p.key === 'return' && field) { const v = Number(typed); if (field === 'length') sel.end = sel.start + v; else { sel[field] = v; if (sel.end < sel.start) sel.end = sel.start; } field = null; }
        if (p.key === 'ctrl+tab') { const next = byTrack[selected[0]].find(([a]) => (sel.start === sel.end ? a >= sel.start : a > sel.start)); if (next) { sel.start = next[0]; sel.end = next[1]; } }
        return true;
      },
    };
    return sim;
  };
  const room = tracks({ Vox: [[0, 100], [200, 300], [900, 1000]], Gtr: [[50, 150], [400, 500]], Bass: [[0, 1000]] }, ['Vox', 'Gtr'], { start: 0, end: 600 });
  const multi = await runScript(`
    const n = await proTools.forEachSelectedTrack(async (name) => {
      const c = await proTools.forEachSelectedClip(async (clip) => log(name, clip.start, clip.end));
      log(name, "clips", c);
    });
    log("tracks", n, proTools.selectedTrackNames().join(","));
    proTools.selectTracks("Bass");
    log("Bass", await proTools.forEachClipInTrack(async () => {}));
    proTools.selectTracks(["Vox"], { add: true });
    log(proTools.selectedTrackNames().join(","));
  `, room);
  assert.deepStrictEqual(multi.logs, ['info: Vox 0 100', 'info: Vox 200 300', 'info: Vox clips 2', 'info: Gtr 50 150', 'info: Gtr 400 500', 'info: Gtr clips 2',
    'info: tracks 2 Vox,Gtr', 'info: Bass 1', 'info: Bass,Vox'], multi.logs.join('\n'));
  assert.deepStrictEqual(room.sel, { start: 0, end: 600 }, 'the time selection is put back');
  const clicks = multi.calls.filter((c) => c.action === 'ui.click' && c.target.within);
  assert.deepStrictEqual(clicks[0], { action: 'ui.click', app: 'com.avid.ProTools', target: { role: 'popUpButton', window: 'Edit: *', within: 'Vox - * Track' }, mouse: true, offsetX: 5, offsetY: 5 });
  await assert.rejects(runScript('await proTools.forEachSelectedTrack(async () => {});', tracks({}, [], { start: 0, end: 0 })), /no track is selected/);
  await assert.rejects(runScript('proTools.selectTracks([]);', {}), /needs one or more track names/);
  const broken = tracks({ Vox: [[0, 100]], Gtr: [] }, ['Vox', 'Gtr'], { start: 0, end: 600 });
  await assert.rejects(runScript('await proTools.forEachSelectedTrack(async (n) => { if (n === "Gtr") throw new Error("stop"); });', broken), /stop/);
  assert.deepStrictEqual(broken.selected, ['Vox', 'Gtr'], 'the tracks are selected again after an error');

  // Grid and nudge: the scale comes from the value's format, then the value is typed into the cluster's field.
  const cluster = (shown = true) => {
    const c = { scale: 'Bars|Beats', grid: '1/4 note', value: '0|1|000', field: false, typed: '' };
    return Object.assign(c, {
      'ui.exists': (p) => shown && p.target.label === 'Grid/Nudge Cluster',
      'ui.select': (p) => { if (p.target.label === 'Nudge value') c.scale = p.value; else c.grid = p.value; return true; },
      'ui.click': (p) => { c.field = p.target.role === 'textField'; c.typed = ''; return true; },
      'keys.type': (p) => { c.typed += p.text; return true; },
      'keys.press': (p) => { if (p.key === 'return' && c.field) { c.value = c.typed; c.field = false; } return true; },
      'ui.getValue': () => ` ${c.value} `,
    });
  };
  const nc = cluster();
  const nudged = await runScript(`
    log(proTools.setNudge("00:00:00:01.00"));
    log(proTools.setNudge("0:00.100"), proTools.nudge());
    proTools.setNudge("000 00 100");
    proTools.setGrid("1 frame");
  `, nc);
  assert.deepStrictEqual(nudged.logs, ['info: 00:00:00:01.00', 'info: 0:00.100 0:00.100']);
  assert.deepStrictEqual([nc.scale, nc.grid, nc.value], ['Min:Secs', '1 frame', '000 00 100'], 'a value in no clear format leaves the scale as it is');
  assert.deepStrictEqual(nudged.calls.find((c) => c.action === 'ui.select').target, { role: 'popUpButton', label: 'Nudge value', window: 'Edit: *', within: 'Grid/Nudge Cluster' });
  await assert.rejects(runScript('proTools.setNudge("1");', cluster(false)), /Turn on Grid\/Nudge in the Edit window's toolbar/);
  await assert.rejects(runScript('proTools.setNudge("");', cluster()), /Give a nudge value/);
  const tcSim = sim([], { start: 0, end: 0 }, 'Bars|Beats');
  const tc = await runScript('proTools.setSelectionInTimecode({ start: "01:00:00:00", length: "00:00:03:00" });', tcSim);
  assert.deepStrictEqual(tc.calls.filter((c) => c.action === 'keys.type').map((c) => c.text), ['01:00:00:00', '00:00:03:00']);
  assert.strictEqual(tcSim.mode, 'Bars|Beats');
  assert.ok(tc.calls.some((c) => c.action === 'menu.click' && c.path[2] === 'Timecode'), 'typed in Timecode');

  // Markers: Window > Memory Locations is opened, its table read by column titles, and closed again.
  const table = {
    columns: ['Sharing Merging', 'Numeration', 'Name', 'Name', 'Main Counter'],
    rows: [
      { cells: ['', '1', '', 'Verse', '1|1|000'], selected: false, values: { 'Sharing Merging': '', Numeration: '1', Name: 'Verse', 'Main Counter': '1|1|000' } },
      { cells: ['', '2', '', 'Chorus', '17|1|000'], selected: true, values: { 'Sharing Merging': '', Numeration: '2', Name: 'Chorus', 'Main Counter': '17|1|000' } },
      { cells: ['', '', '', '', ''], selected: false, values: {} },
    ],
  };
  const mk = await runScript('log(JSON.stringify(proTools.markers())); proTools.goToMarker(12);', { 'window.list': ['Edit: Song'], 'ui.table': table });
  assert.deepStrictEqual(JSON.parse(mk.logs[0].slice(6)), [{ number: 1, name: 'Verse', time: '1|1|000', selected: false }, { number: 2, name: 'Chorus', time: '17|1|000', selected: true }]);
  assert.deepStrictEqual(mk.calls.map((c) => c.action).slice(0, 5), ['window.list', 'menu.click', 'wait.window', 'ui.table', 'window.close']);
  assert.deepStrictEqual(mk.calls.find((c) => c.action === 'ui.table').target, { role: 'table', label: 'Memory Locations', window: 'Memory Locations' });
  assert.deepStrictEqual(mk.calls.filter((c) => c.action === 'keys.press').map((c) => c.key), ['num.', 'num1', 'num2', 'num.']);
  const open = await runScript('proTools.markers();', { 'window.list': ['Memory Locations'], 'ui.table': table });
  assert.ok(!open.calls.some((c) => c.action === 'window.close' || c.action === 'menu.click'), 'a window that was open stays open');
  await assert.rejects(runScript('proTools.markers();', { 'window.list': ['Memory Locations'], 'ui.table': { columns: ['Numeration', 'Comments'], rows: [] } }), /shows no Name column/);
  await assert.rejects(runScript('proTools.goToMarker("two");', {}), /is a number/);
  // Stepping goes from the current row (Chorus, 2) in number order; adding a marker names it and leaves the number.
  const step = await runScript('log(proTools.stepMarker(-1).name); proTools.addMarker("Bridge");', { 'window.list': ['Edit: Song'], 'ui.table': table });
  assert.deepStrictEqual(step.logs, ['info: Verse']);
  assert.deepStrictEqual(step.calls.filter((c) => c.action === 'keys.press').map((c) => c.key), ['num.', 'num1', 'num.', 'enter']);
  assert.deepStrictEqual(step.calls.filter((c) => c.action === 'ui.setValue').map((c) => [c.target.index, c.value]), [[1, 'Bridge']]);
  await assert.rejects(runScript('proTools.stepMarker();', { 'window.list': ['Edit: Song'], 'ui.table': table }), /no location after the last/);
  await assert.rejects(runScript('proTools.stepMarker(0);', {}), /whole number/);

  // Pro Tools' scripting interface: steps, no clicks.
  const sdk = await runScript(`
    proTools.solo("Drums VCA", "toggle");
    proTools.mute(["Vox", "Gtr"], false);
    proTools.sdkSelectTracks("Vox", { add: true });
    log(proTools.tracks("VCA").length, proTools.sdk("GetSessionName").session_name);
  `, { 'ptsl.tracks': [{ name: 'Drums VCA' }], 'ptsl.send': { session_name: 'Song 1' } });
  assert.deepStrictEqual(sdk.calls, [
    { action: 'ptsl.trackState', tracks: ['Drums VCA'], state: 'Solo', value: 'Toggle' },
    { action: 'ptsl.trackState', tracks: ['Vox', 'Gtr'], state: 'Mute', value: 'Off' },
    { action: 'ptsl.selectTracks', tracks: ['Vox'], mode: 'Add' },
    { action: 'ptsl.tracks', only: 'VCA' },
    { action: 'ptsl.send', command: 'GetSessionName', body: {} },
  ]);
  assert.deepStrictEqual(sdk.logs, ['info: 1 Song 1']);
  await assert.rejects(runScript('proTools.mute([]);'), /Name one or more tracks/);
  const upNext = await runScript('log(proTools.nextSession({ skipLabel: "Green" }).name); proTools.nextSession();', { 'ptsl.nextSession': { name: 'Song 2' } });
  assert.deepStrictEqual(upNext.calls, [{ action: 'ptsl.nextSession', skipLabel: 'Green' }, { action: 'ptsl.nextSession' }]);
  assert.deepStrictEqual(upNext.logs, ['info: Song 2']);

  // Uncaught failures reject the script.
  await assert.rejects(runScript('await keys.press("cmd+s");', { 'keys.press': new Error('boom') }), /boom/);
  console.log('script prelude tests passed');
})().catch((e) => { console.error(e); process.exit(1); });
