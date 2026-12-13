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
      calls.push({ action, ...JSON.parse(params) });
      if (results[action] instanceof Error) return JSON.stringify({ ok: false, error: results[action].message });
      return JSON.stringify({ ok: true, value: results[action] ?? true });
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

  // Uncaught failures reject the script.
  await assert.rejects(runScript('await keys.press("cmd+s");', { 'keys.press': new Error('boom') }), /boom/);
  console.log('script prelude tests passed');
})().catch((e) => { console.error(e); process.exit(1); });
