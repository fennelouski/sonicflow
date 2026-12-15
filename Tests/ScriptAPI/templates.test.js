// Runs every script template from Engine/ScriptTemplates.swift through the script prelude with a fake native
// bridge, so each one is valid JavaScript, uses calls the prelude has, and finishes.
// node Tests/ScriptAPI/templates.test.js
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const swift = fs.readFileSync(path.join(__dirname, '../../ScriptAPI/Prelude.swift'), 'utf8');
const prelude = /#"""\n([\s\S]*?)\n"""#/.exec(swift)[1];
const source = fs.readFileSync(path.join(__dirname, '../../Engine/ScriptTemplates.swift'), 'utf8');
const templates = [...source.matchAll(/ScriptTemplate\(id: "([^"]+)"[\s\S]*?source: #"""\n([\s\S]*?)\n"""#\)/g)].map((m) => ({ id: m[1], code: m[2] }));

async function run(code, answers) {
  const calls = [], logs = [];
  const answer = (action, params) => (typeof answers[action] === 'function' ? answers[action](params) : answers[action] ?? true);
  const sandbox = {
    __native: (action, params) => { const p = JSON.parse(params); calls.push({ action, ...p }); return Promise.resolve(JSON.stringify(answer(action, p))); },
    __nativeSync: (action, params) => { const p = JSON.parse(params); calls.push({ action, ...p }); return JSON.stringify({ ok: true, value: answer(action, p) }); },
    __log: (level, m) => logs.push(`${level}: ${m}`),
    __getVar: () => '', __setVar: () => {},
  };
  vm.createContext(sandbox);
  vm.runInContext(prelude, sandbox);
  vm.runInContext('var input = {"song":"Moonlight"};', sandbox);
  sandbox.__src = `return (async () => {\n${code.replace(/APP_ID/g, 'com.avid.ProTools')}\n})();`;
  await vm.runInContext('(new Function(__src))()', sandbox);
  return { calls, logs };
}

(async () => {
  assert.ok(templates.length >= 7, `found ${templates.length} templates`);
  const answers = {
    'input.prompt': (p) => (/Folder/.test(JSON.stringify(p)) ? '~/Music/Bounces' : /comma/.test(JSON.stringify(p)) ? 'Intro, Verse, , Chorus' : 'Verse'),
    'input.choose': 'Mixing',
    'state.get': 4,
    'files.list': ['/b/Moonlight mix.wav', '/b/mix v2.wav'],
  };
  // A Pro Tools Edit window with three clips, two of them selected, for the each-clip template.
  const editWindow = () => {
    const clips = [[0, 1000], [1500, 3000], [6000, 7000]], sel = { start: 0, end: 3000 };
    const names = { 'Edit Selection Start': 'start', 'Edit Selection End': 'end', 'Edit Selection Length': 'length' };
    let mode = 'Min:Secs', field = null, typed = '';
    return {
      'menu.isChecked': (p) => p.path[2] === mode,
      'menu.click': (p) => { mode = p.path[2]; return true; },
      'ui.getValue': (p) => (names[p.target.label] === 'length' ? String(sel.end - sel.start) : String(sel[names[p.target.label]] ?? '')),
      'ui.click': (p) => { field = names[p.target.label]; typed = ''; return true; },
      'keys.type': (p) => { typed += p.text; return true; },
      'keys.press': (p) => {
        if (p.key === 'return' && field) { if (field === 'length') sel.end = sel.start + Number(typed); else sel[field] = Number(typed); field = null; }
        if (p.key === 'ctrl+tab') { const next = clips.find(([a]) => (sel.start === sel.end ? a >= sel.start : a > sel.start)); if (next) { sel.start = next[0]; sel.end = next[1]; } }
        return true;
      },
    };
  };
  for (const t of templates) {
    const { calls, logs } = await run(t.code, t.id === 'each-clip' ? { ...answers, ...editWindow() } : answers);
    assert.ok(calls.length > 0, `${t.id} made no calls`);
    if (t.id === 'deck-list') {
      const set = calls.find((c) => c.action === 'state.set');
      assert.deepStrictEqual(set && set.value, ['Intro', 'Verse', 'Chorus'], `deck-list saves the trimmed names: ${JSON.stringify(calls)}`);
    }
    if (t.id === 'counter') assert.strictEqual(calls.find((c) => c.action === 'state.set').value, 5);
    if (t.id === 'rename-files') {
      const renames = calls.filter((c) => c.action === 'files.rename');
      assert.strictEqual(renames.length, 1, 'the file that already has the song name is skipped');
      assert.ok(logs.some((l) => l.includes('Renamed 1 of 2')), logs.join('\n'));
    }
    if (t.id === 'each-clip') assert.deepStrictEqual(logs, ['info: Clip 1: 0 to 1000', 'info: Clip 2: 1500 to 3000', 'info: 2 clips'], logs.join('\n'));
  }
  console.log(`script templates passed: ${templates.map((t) => t.id).join(', ')}`);
})().catch((e) => { console.error(e); process.exit(1); });
