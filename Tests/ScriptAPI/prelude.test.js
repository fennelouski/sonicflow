// Runs the script prelude in Node with a fake native bridge and checks the steps scripts produce.
// node Tests/ScriptAPI/prelude.test.js
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const swift = fs.readFileSync(path.join(__dirname, '../../ScriptAPI/Prelude.swift'), 'utf8');
const prelude = /#"""\n([\s\S]*?)\n"""#/.exec(swift)[1];

async function runScript(source, results = {}) {
  const calls = [], logs = [], vars = {};
  const sandbox = {
    __native: (action, params) => {
      calls.push({ action, ...JSON.parse(params) });
      if (results[action] instanceof Error) return Promise.reject(results[action]);
      return Promise.resolve(JSON.stringify(results[action] ?? true));
    },
    __nativeSync: (action, params) => {
      const p = JSON.parse(params);
      calls.push({ action, ...p });
      const r = typeof results[action] === 'function' ? results[action](p) : results[action];
      if (r instanceof Error) return JSON.stringify({ ok: false, error: r.message });
      return JSON.stringify({ ok: true, value: r ?? true });
    },
    __log: (level, m) => logs.push(`${level}: ${m}`),
    __getVar: (k) => (k in vars ? JSON.stringify(vars[k]) : ''),
    __setVar: (k, v) => { vars[k] = JSON.parse(v); },
  };
  vm.createContext(sandbox);
  vm.runInContext(prelude, sandbox);
  vm.runInContext('var input = {"trackName":"Lead Vox"};', sandbox);
  sandbox.__src = `return (async () => {\n${source}\n})();`;
  await vm.runInContext('(new Function(__src))()', sandbox);
  return { calls, logs, vars };
}

(async () => {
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

  // Uncaught failures reject the script.
  await assert.rejects(runScript('await keys.press("cmd+s");', { 'keys.press': new Error('boom') }), /boom/);
  console.log('script prelude tests passed');
})().catch((e) => { console.error(e); process.exit(1); });
