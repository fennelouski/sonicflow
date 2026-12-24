// Runs SoundFlow-style scripts against the compatibility layer with a fake synchronous bridge.
// node Tests/ScriptAPI/soundflow.test.js
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (f) => fs.readFileSync(path.join(__dirname, '../../ScriptAPI', f), 'utf8');
const prelude = /#"""\n([\s\S]*?)\n"""#/.exec(read('Prelude.swift'))[1];
const compat = /static let body = #"""\n([\s\S]*?)\n"""#/.exec(read('SoundFlowCompat.swift'))[1];

function run(source, results = {}, input = {}) {
  const calls = [], logs = [], state = {};
  const answer = (action, p) => {
    const r = typeof results[action] === 'function' ? results[action](p) : results[action];
    if (r instanceof Error) return { ok: false, error: r.message };
    return { ok: true, value: r === undefined ? true : r };
  };
  const sandbox = {
    __native: (action, params) => { const p = JSON.parse(params); calls.push({ action, ...p }); return Promise.resolve(JSON.stringify(answer(action, p).value)); },
    __nativeSync: (action, params) => { const p = JSON.parse(params); calls.push({ action, ...p }); return JSON.stringify(answer(action, p)); },
    __log: (level, m) => logs.push(`${level}: ${m}`),
    __getVar: () => '', __setVar: () => {},
    __getState: (k) => (k in state ? JSON.stringify(state[k]) : ''),
    __setState: (k, v) => { state[k] = JSON.parse(v); },
    __sfMissing: { trackScrollToView: 'This Pro Tools track helper isn\'t supported yet.' },
  };
  vm.createContext(sandbox);
  vm.runInContext(prelude, sandbox);
  vm.runInContext(`var input = ${JSON.stringify(input)};`, sandbox);
  vm.runInContext(compat, sandbox);
  sandbox.__src = `return (async () => {\n${source}\n})();`;
  return vm.runInContext('(new Function(__src))()', sandbox).then(() => ({ calls, logs, state }), (e) => { if (e instanceof Object) { e.calls = calls; e.logs = logs; } throw e; });
}

(async () => {
  // A typical forum script: activate, menu, wait for a window, fill it in, press a button.
  const pt = 'com.avid.ProTools';
  let r = await run(`
    sf.ui.proTools.appActivateMainWindow();
    sf.ui.proTools.menuClick({ menuPath: ["Track", "New..."] });
    const win = sf.ui.proTools.windows.whoseTitle.is("New Tracks").first;
    win.elementWaitFor();
    win.popupButtons.whoseDescription.is("Track Format").first.popupMenuSelect({ menuPath: ["Stereo"] });
    win.textFields.first.elementSetTextFieldWithAreaValue({ value: event.props.name });
    win.buttons.whoseTitle.is("Create").first.elementClick();
    sf.keyboard.press({ keys: "numpad enter, cmd + s", repetitions: 2 });
    sf.wait({ intervalMs: 250 });
    log("made", event.props.name);
  `, {}, { name: 'Lead Vox' });
  assert.deepStrictEqual(r.calls, [
    { action: 'app.activate', app: pt },
    { action: 'menu.click', app: pt, path: ['Track', 'New...'] },
    { action: 'wait.window', app: pt, title: 'New Tracks', timeoutMs: 5000 },
    { action: 'ui.setValue', app: pt, target: { role: 'popUpButton', label: 'Track Format', window: 'New Tracks' }, value: 'Stereo' },
    { action: 'ui.setValue', app: pt, target: { role: 'textField', window: 'New Tracks' }, value: 'Lead Vox' },
    { action: 'ui.click', app: pt, target: { role: 'button', label: 'Create', window: 'New Tracks' } },
    { action: 'keys.press', key: 'enter' }, { action: 'keys.press', key: 'cmd+s' },
    { action: 'keys.press', key: 'enter' }, { action: 'keys.press', key: 'cmd+s' },
    { action: 'wait.time', ms: 250 },
  ]);
  assert.deepStrictEqual(r.logs, ['info: made Lead Vox']);

  // Filters become wildcard labels; roles from whoseRole lose their AX prefix; any app by bundle ID.
  r = await run(`
    const logic = sf.ui.app("com.apple.logic10");
    logic.mainWindow.groups.whoseTitle.startsWith("Track").first.elementClick({ actionName: "AXShowMenu" });
    logic.windows.whoseTitle.contains("Mixer").first.buttons.whoseDescription.endsWith("Solo").first.elementClick();
    logic.mainWindow.children.whoseRole.is("AXCheckBox").whoseTitle.is("Cycle").first.checkboxSet({ targetValue: "Enable" });
  `);
  assert.deepStrictEqual(r.calls.map((c) => [c.action, c.target]), [
    ['ui.rightClick', { role: 'group', label: 'Track*' }],
    ['ui.click', { role: 'button', label: '*Solo', window: '*Mixer*' }],
    ['ui.setValue', { role: 'CheckBox', label: 'Cycle' }],
  ]);
  assert.strictEqual(r.calls[2].value, true);

  // Reading state: exists, value, menu checks, window lists; targetValue only clicks when needed.
  r = await run(`
    const pt = sf.ui.proTools;
    if (!pt.getMenuItem("Options", "Loop Playback").isMenuChecked) log("loop off");
    pt.menuClick({ menuPath: ["Options", "Click"], targetValue: "Enable" });
    pt.menuClick({ menuPath: ["Options", "Click"], targetValue: "Disable" });
    const counter = pt.mainWindow.textFields.whoseTitle.is("Main Counter").first.value.invalidate().value;
    log(counter, pt.windows.whoseTitle.startsWith("Edit:").first.exists, pt.windows.allItems.length);
  `, { 'menu.isChecked': (p) => p.path[1] === 'Click', 'ui.getValue': '1:02:000', 'window.list': ['Edit: Song', 'Mix: Song'] });
  assert.deepStrictEqual(r.logs, ['info: loop off', 'info: 1:02:000 true 2']);
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'menu.click').map((c) => c.path), [['Options', 'Click']], 'Enable on a checked item does nothing');

  // Errors: thrown by default, returned with onError Continue, passed to a callback, or replaced by a message.
  r = await run(`
    const a = sf.ui.proTools.mainWindow.buttons.whoseTitle.is("Nope").first.elementClick({ onError: "Continue" });
    log(a.success, a.error);
    sf.ui.proTools.mainWindow.buttons.whoseTitle.is("Nope").first.elementClick({}, (e) => log("cb", e.message));
    try { sf.ui.proTools.mainWindow.buttons.whoseTitle.is("Nope").first.elementClick({}, "Couldn't find Nope"); } catch (e) { log(e.message); }
  `, { 'ui.click': new Error('No Nope button.') });
  assert.deepStrictEqual(r.logs, ['info: false No Nope button.', 'info: cb No Nope button.', "info: Couldn't find Nope"]);
  await assert.rejects(run('sf.keyboard.press({ keys: "cmd+s" });', { 'keys.press': new Error('boom') }), /boom/);

  // Dialogs, commands, shell, files, clipboard and globalState.
  r = await run(`
    const name = sf.interaction.displayDialog({ prompt: "Mix name?", defaultAnswer: "Mix 1" }).text;
    const pick = sf.interaction.displayDialog({ prompt: "Which?", buttons: ["Cancel", "Stems", "Mix"], cancelButton: "Cancel" }).button;
    sf.soundflow.runCommand({ commandId: "pt-print-mix", props: { name } });
    const out = sf.system.exec({ commandLine: "echo hi" }).result;
    const files = sf.file.directoryGetFiles({ path: "~/Bounces", searchPattern: "*.wav" }).paths;
    sf.clipboard.setText({ text: name });
    globalState.count = (globalState.count || 0) + 1;
    log(name, pick, out, files.length, globalState.count, confirm("Sure?"));
  `, { 'input.prompt': 'Final', 'input.choose': 'Stems', 'system.shell': 'hi\n', 'files.list': ['a.wav'] });
  assert.deepStrictEqual(r.logs, ['info: Final Stems hi 1 1 true']);
  assert.deepStrictEqual(r.calls.find((c) => c.action === 'input.choose').options, ['Stems', 'Mix']);
  assert.deepStrictEqual(r.calls.find((c) => c.action === 'flow.runCommand'), { action: 'flow.runCommand', command: 'pt-print-mix', inputs: { name: 'Final' } });
  assert.deepStrictEqual(r.state, { 'script.global.count': 1 });

  // Unsupported calls fail with advice, not a TypeError.
  await assert.rejects(run('sf.ui.proTools.trackScrollToView();'), /trackScrollToView isn't supported in SonicFlow yet\. This Pro Tools track helper/);

  // Pro Tools tracks: names come from the Edit window's headers and the Track List's selected rows.
  const lists = (p) => p.target.within === 'Track List'
    ? [{ role: 'AXButton', title: 'Selected. Lead Vox' }, { role: 'AXButton', title: 'Selected. Open. BV 1' }]
    : [{ role: 'AXGroup', title: 'Kick - Audio Track ' }, { role: 'AXGroup', title: 'Lead Vox - Audio Track ' }, { role: 'AXGroup', title: 'FX - Rev - Aux Track ' }];
  r = await run(`
    const pt = sf.ui.proTools;
    log(pt.visibleTrackNames.join("|"), pt.selectedTrackNames.join("|"), pt.selectedTrackCount, pt.selectedTrack.normalizedTrackName);
    pt.trackSelectByName({ names: ["Kick", "Lead Vox"] });
    const vox = pt.trackGetByName({ name: "Lead Vox" }).track;
    vox.buttons.whoseTitle.is("Solo").first.elementClick();
    log(vox.isMuted);
    pt.trackSetMuteByName({ trackNames: ["Lead Vox"], targetValue: "Enable" });
  `, { 'ui.list': lists, 'ui.getValue': 'on state' });
  assert.deepStrictEqual(r.logs, ['info: Kick|Lead Vox|FX - Rev Lead Vox|BV 1 2 Lead Vox', 'info: true']);
  const edit = 'Edit: *';
  assert.deepStrictEqual(r.calls.filter((c) => c.action !== 'ui.list' && c.action !== 'ui.getValue'), [
    { action: 'ui.click', app: pt, target: { window: edit, within: 'Kick - * Track', role: 'popUpButton' }, mouse: true, offsetX: 5, offsetY: 5 },
    { action: 'ui.click', app: pt, target: { window: edit, within: 'Lead Vox - * Track', role: 'popUpButton' }, mouse: true, modifiers: 'cmd', offsetX: 5, offsetY: 5 },
    { action: 'ui.exists', app: pt, target: { role: 'group', label: 'Lead Vox - * Track', window: edit } },
    { action: 'ui.click', app: pt, target: { role: 'button', label: 'Solo', window: edit, within: 'Lead Vox - * Track' } },
  ], 'already muted, so Enable clicks nothing');
  // Deselect all option-clicks the first selected name; nothing selected means nothing to click. Modals wait on the app's dialogs.
  r = await run(`sf.ui.proTools.trackDeselectAll(); sf.ui.proTools.waitForNoModals({ timeout: 3000 });`, { 'ui.list': lists });
  assert.deepStrictEqual(r.calls.filter((c) => c.action !== 'ui.list'), [
    { action: 'ui.click', app: pt, target: { window: edit, within: 'Lead Vox - * Track', role: 'popUpButton' }, mouse: true, modifiers: 'opt', offsetX: 5, offsetY: 5 },
    { action: 'wait.noDialog', app: pt, timeoutMs: 3000 },
  ]);
  r = await run(`sf.ui.proTools.trackDeselectAll();`, { 'ui.list': [] });
  assert.deepStrictEqual(r.calls.map((c) => c.action), ['ui.list']);
  // Scroll to a track through Track > Scroll to Track.
  r = await run(`sf.ui.proTools.trackGetByName({ name: "Lead Vox" }).track.trackScrollToView();`, { 'ui.list': lists, 'ui.exists': true });
  assert.deepStrictEqual(r.calls.filter((c) => !['ui.list', 'ui.exists'].includes(c.action)), [
    { action: 'menu.click', app: pt, path: ['Track', 'Scroll to Track...'] },
    { action: 'wait.time', ms: 250 },
    { action: 'keys.type', app: pt, text: 'Lead Vox' },
    { action: 'keys.press', app: pt, key: 'return' },
    { action: 'wait.noDialog', app: pt, timeoutMs: 3000 },
  ]);
  // Looking inside a titled control scopes the search with `within`; anything harder to name goes in `inside`.
  const main = 'sf.ui.proTools.mainWindow';
  const targetOf = async (code, results) => (await run(code, results)).calls.pop().target;
  assert.deepStrictEqual(await targetOf(`${main}.groups.whoseTitle.is("Bass - Audio Track ").first.buttons.whoseTitle.is("Solo").first.elementClick();`),
    { role: 'button', label: 'Solo', within: 'Bass - Audio Track ' });
  assert.deepStrictEqual(await targetOf(`${main}.groups.first.buttons.whoseTitle.is("Solo").first.elementClick();`),
    { role: 'button', label: 'Solo', inside: [{ role: 'group' }] });
  // A section inside one track's strip keeps the track: every strip has a section by that name.
  assert.deepStrictEqual(await targetOf(`sf.ui.proTools.mixWindow.groups.whoseTitle.is("Bass - Audio Track ").first.groups.whoseTitle.is("Sends A-E").first
      .buttons.whoseTitle.is("Send selector B").first.elementClick();`),
    { role: 'button', label: 'Send selector B', window: 'Mix: *', inside: [{ role: 'group', label: 'Sends A-E', within: 'Bass - Audio Track ' }] });
  // An item of allItems is named by its ref, and by its place when that has gone.
  assert.deepStrictEqual(await targetOf(`${main}.groups.whoseTitle.endsWith("Track ").allItems[1].buttons.first.elementClick();`, { 'ui.list': [{ ref: 'c1' }, { ref: 'c2' }] }),
    { role: 'button', inside: [{ role: 'group', label: '*Track ', index: 1, ref: 'c2' }] });
  // Tables by row and cell; `children` are the control's own; each control's text is read when asked for.
  r = await run(`
    const table = sf.ui.proTools.windows.whoseTitle.is("Things").first.tables.whoseTitle.is("List").first;
    const row = table.children.whoseRole.is("AXRow").allItems[1], cell = row.children.whoseRole.is("AXCell").allItems[2];
    log(row.role.value, cell.textFields.first.title.value, cell.frame.w, cell.role.invalidate().value);
  `, { 'ui.list': (p) => (p.target.role === 'textField' ? [{ title: 'Kick bus' }] : p.details ? [{ frame: { x: 1, y: 2, w: 30, h: 4 } }]
    : [0, 1, 2].map((i) => ({ ref: `${p.target.role}${i}`, role: p.target.role === 'Row' ? 'AXRow' : 'AXCell' }))) });
  assert.deepStrictEqual(r.logs, ['info: AXRow Kick bus 30 AXCell']);
  const list = { role: 'table', label: 'List' }, rowsAt = { role: 'Row', window: 'Things', inside: [list], direct: true };
  assert.deepStrictEqual(r.calls.filter((c) => c.refs).map((c) => c.target), [rowsAt,
    { role: 'Cell', window: 'Things', inside: [list, { role: 'Row', direct: true, index: 1, ref: 'Row1' }], direct: true }]);
  // A window found by part of its title gives its whole title, and its place on screen.
  r = await run(`const w = sf.ui.proTools.windows.whoseTitle.startsWith("Plug-in:").first; log(w.title.invalidate().value, w.frame.w);`,
    { 'window.list': ['Edit: Song', 'Plug-in: Bass'], 'ui.list': [{ frame: { x: 0, y: 0, w: 640, h: 480 } }] });
  assert.deepStrictEqual(r.logs, ['info: Plug-in: Bass 640']);
  assert.deepStrictEqual(r.calls.pop().target, { role: 'window', window: 'Plug-in:*' });

  // trackSetMute and trackSetSolo press only when needed; makeVisible shows a hidden track, and leaves a shown one alone.
  const shown = { 'ui.getValue': 'on state', 'ui.exists': (p) => p.target.window === edit };
  r = await run(`const t = sf.ui.proTools.trackGetByName({ name: "Bass", makeVisible: true }).track;
    t.trackSetMute({ targetValue: "Enable" }); t.trackSetMute({ targetValue: "Disable" }); t.trackSetSolo({ targetValue: "Toggle" });`, shown);
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'ui.click').map((c) => c.target.label), ['Mute', 'Solo']);
  assert(!r.calls.some((c) => c.action === 'ptsl.send'));
  // With only the Mix window open, the track's strip there is used.
  r = await run(`sf.ui.proTools.trackGetByName({ name: "Bass" }).track.trackSetMute({ targetValue: "Toggle" });`, { 'ui.exists': (p) => p.target.window === 'Mix: *' });
  assert.deepStrictEqual(r.calls.pop().target, { role: 'button', label: 'Mute', window: 'Mix: *', within: 'Bass - * Track' });
  r = await run(`log(sf.ui.proTools.trackGetByName({ name: "Nope", makeVisible: true }).track);`, { 'ui.exists': false });
  assert.deepStrictEqual(r.logs, ['warn: Pro Tools shows no track called Nope.', 'info: null']);

  // Inserts: the window that opened comes back, Command-Control-click switches active, and a path goes along with the name.
  let opened = false;
  r = await run(`const t = sf.ui.proTools.trackGetByName({ name: "Bass" }).track;
    log(t.trackInsertToggleShow({ insertNumber: 1, targetValue: "Enable", waitForInsertWindow: true }).window.title.value);
    t.trackInsertToggleActive({ insertNumber: 2 });
    t.trackInsertOrSendSelect({ insertOrSend: "Insert", pluginNumber: 3, pluginPath: ["multichannel plug-in", "EQ", "EQ3 7-Band"] });`,
    { 'ui.getValue': 'closed', 'ui.click': () => { opened = true; return true; }, 'window.list': () => (opened ? ['Plugin: Bass', 'Edit: Song'] : ['Edit: Song']) });
  assert.deepStrictEqual(r.logs, ['info: Plugin: Bass']);
  assert.deepStrictEqual(r.calls.filter((c) => c.modifiers).map((c) => [c.target.label, c.modifiers]), [['Insert Assignment B', 'cmd+ctrl']]);
  assert.deepStrictEqual(r.calls.pop().path, ['multichannel plug-in', 'EQ', 'EQ3 7-Band']);

  // The mouse, dialogs that go on after Cancel, and older scripts' Button and Text.
  r = await run(`const was = sf.mouse.getPosition().position;
    sf.mouse.simulateDrag({ startPosition: { x: 1, y: 2 }, endPosition: { x: 3, y: 4 }, isOption: true });
    sf.mouse.setPosition({ position: was });
    const a = sf.interaction.displayDialog({ prompt: "Name?", buttons: ["Cancel", "OK"], defaultAnswer: "" });
    log(a.Button, a.Text);
    log(sf.interaction.displayDialog({ prompt: "Go?", buttons: ["Cancel", "Go"], cancelButton: "Cancel", onCancel: "Continue" }).button);`,
    { 'mouse.position': { x: 9, y: 8 }, 'input.prompt': '7', 'input.confirm': new Error('You cancelled the prompt.') });
  assert.deepStrictEqual(r.calls.slice(0, 3), [{ action: 'mouse.position' }, { action: 'mouse.drag', fromX: 1, fromY: 2, toX: 3, toY: 4, modifiers: 'opt' }, { action: 'mouse.move', x: 9, y: 8 }]);
  assert.deepStrictEqual(r.logs, ['info: OK 7', 'info: Cancel']);

  // The Pro Tools pack's insert commands use these helpers.
  const insert3 = fs.readFileSync(path.join(__dirname, '../../Packs/pro-tools-starter/commands/pt-open-insert-3.js'), 'utf8').replace(/^\/\* @command[\s\S]*?\*\/\n/, '');
  r = await run(insert3, { 'ui.list': lists });
  assert.deepStrictEqual(r.calls.pop().target, { role: 'button', label: 'Insert Assignment C', window: edit, within: 'Lead Vox - * Track' });
  await assert.rejects(run(insert3, { 'ui.list': [] }), /Select a track first/);
  // Bypass insert Command-clicks the slot; memory locations type period, the digits and period on the keypad.
  const packScript = (id) => fs.readFileSync(path.join(__dirname, `../../Packs/pro-tools-starter/commands/${id}.js`), 'utf8').replace(/^\/\* @command[\s\S]*?\*\/\n/, '');
  r = await run(packScript('pt-bypass-insert'), { 'ui.list': lists }, { insert: 7 });
  assert.deepStrictEqual(r.calls.pop(), { action: 'ui.click', app: pt, target: { role: 'button', label: 'Insert Assignment G', window: edit, within: 'Lead Vox - * Track' }, mouse: true, modifiers: 'cmd' });
  await assert.rejects(run(packScript('pt-bypass-insert'), { 'ui.list': lists }, { insert: 11 }), /from 1 to 10/);
  r = await run(packScript('pt-memory-location'), {}, { location: 12 });
  assert.deepStrictEqual(r.calls.map((c) => c.key), ['num.', 'num1', 'num2', 'num.']);
  assert(r.calls.every((c) => c.action === 'keys.press' && c.app === pt));
  await assert.rejects(run(packScript('pt-memory-location'), {}, { location: 'intro' }), /is a number/);
  // Go to marker by name: reads the window, offers protools.markers, goes to the chosen item's number.
  const twoMarkers = { columns: ['Numeration', 'Name'], rows: [{ cells: ['1', 'Verse'], selected: false, values: {} }, { cells: ['4', ''], selected: false, values: {} }] };
  r = await run(packScript('pt-choose-marker'), { 'window.list': ['Edit: Song'], 'ui.table': twoMarkers, 'input.choose': { title: 'Location 4', number: 4 } });
  assert.deepStrictEqual(r.calls.find((c) => c.action === 'state.set' && c.key === 'protools.markers').value, [{ title: 'Verse', number: 1 }, { title: 'Location 4', number: 4 }], 'an unnamed location gets a title');
  assert.deepStrictEqual(r.calls.find((c) => c.action === 'input.choose').fromState, 'protools.markers');
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'keys.press').map((c) => c.key), ['num.', 'num4', 'num.']);
  // Insert EQ3 finds the first unassigned slot, then finds EQ3 7-Band by name in its menu.
  const eq3 = fs.readFileSync(path.join(__dirname, '../../Packs/pro-tools-starter/commands/pt-insert-eq3.js'), 'utf8').replace(/^\/\* @command[\s\S]*?\*\/\n/, '');
  r = await run(eq3, {
    'ui.list': lists,
    'ui.getValue': (p) => (p.target.label === 'Insert Assignment A' ? 'open' : 'unassigned'),
    'ui.popUpFind': ['multichannel plugin', 'EQ', 'EQ3 7-Band (stereo)'],
  });
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'ui.popUpFind').map((c) => [c.target.label, c.target.within, c.name]), [
    ['Insert selector B', 'Lead Vox - * Track', 'EQ3 7-Band'],
  ]);
  await assert.rejects(run(eq3, { 'ui.list': lists, 'ui.getValue': 'open' }), /Inserts A to E are all used on Lead Vox/);
  r = await run('log(sf.ui.proTools.trackGetByName({ name: "Gone" }).track);', { 'ui.exists': false });
  assert.deepStrictEqual(r.logs, ['warn: Pro Tools shows no track called Gone.', 'info: null']);
  // allItems on controls lists matches; each item targets its own match by index. Submenu paths pass as a list.
  r = await run(`
    const inserts = sf.ui.proTools.mainWindow.popupButtons.whoseDescription.startsWith("Insert selector").allItems;
    log(inserts.length, inserts[1].title.value);
    inserts[1].elementClick();
    inserts[0].popupMenuSelect({ menuPath: ["plug-in", "EQ", "EQ3 7-Band (mono)"] });
  `, { 'ui.list': [{ role: 'AXPopUpButton', label: 'Insert selector A' }, { role: 'AXPopUpButton', label: 'Insert selector B' }] });
  assert.deepStrictEqual(r.logs, ['info: 2 Insert selector B']);
  assert.deepStrictEqual(r.calls.slice(1).map((c) => [c.action, c.target.index, c.value]), [
    ['ui.click', 1, undefined], ['ui.setValue', 0, ['plug-in', 'EQ', 'EQ3 7-Band (mono)']]]);
  assert.deepStrictEqual(r.calls[0].target, { role: 'popUpButton', label: 'Insert selector*' });
  // whoseValue filters by the control's current value, alone or with one title filter.
  r = await run('sf.ui.proTools.windows.whoseTitle.is("Playback Engine").first.popupButtons.whoseValue.endsWith(" Samples").first.popupMenuSelect({ menuPath: ["1024 Samples"] });');
  assert.deepStrictEqual(r.calls.pop().target, { role: 'popUpButton', value: '* Samples', window: 'Playback Engine' });
  await assert.rejects(run('sf.ui.proTools.mainWindow.buttons.whoseValue.is("x").whoseValue.is("y").first;'), /Two value filters/);

  // The Pro Tools starter's Insert plug-in: the first free insert, then ui.popUpFind on its selector.
  const insertJS = fs.readFileSync(path.join(__dirname, '../../Packs/pro-tools-starter/commands/pt-insert-plugin.js'), 'utf8').replace(/^\/\* @command[\s\S]*?\*\/\n/, '');
  const assigned = (p) => (/Insert Assignment [AB]$/.test(p.target.label) ? 'Dyn3' : 'unassigned');
  r = await run(insertJS, { 'ui.list': lists, 'ui.getValue': assigned, 'ui.popUpFind': ['multichannel plugin', 'Reverb', 'D-Verb (stereo)'] }, { plugin: 'D-Verb', slot: 'First free' });
  const find = r.calls.find((c) => c.action === 'ui.popUpFind');
  assert.deepStrictEqual(find, { action: 'ui.popUpFind', app: pt, target: { role: 'button', label: 'Insert selector C', window: 'Edit: *', within: 'Lead Vox - * Track' }, name: 'D-Verb', replace: false });
  assert.deepStrictEqual(r.logs, ['info: Inserted D-Verb (stereo) on insert C.']);
  r = await run(insertJS, { 'ui.list': lists, 'ui.popUpFind': ['plugin', 'Trim (mono)'] }, { plugin: 'Trim', slot: 'A', replace: true });
  assert.strictEqual(r.calls.find((c) => c.action === 'ui.popUpFind').target.label, 'Insert selector A');
  assert.strictEqual(r.calls.find((c) => c.action === 'ui.popUpFind').replace, true);
  await assert.rejects(run(insertJS, { 'ui.list': lists }, { plugin: ' ', slot: 'A' }), /Name the plug-in/);

  // The Pro Tools starter's Tracks deck: Refresh reads the names into state, and Select track clicks one and records it.
  const packJS = (id) => fs.readFileSync(path.join(__dirname, `../../Packs/pro-tools-starter/commands/${id}.js`), 'utf8').replace(/^\/\* @command[\s\S]*?\*\/\n/, '');
  r = await run(packJS('pt-track-names'), { 'ui.list': lists });
  const sets = r.calls.filter((c) => c.action === 'state.set').map((c) => [c.key, c.value]);
  assert.deepStrictEqual(sets, [['protools.trackNames', ['Kick', 'Lead Vox', 'FX - Rev']], ['protools.selectedTrack', 'Lead Vox']]);
  assert.deepStrictEqual(r.logs, ['info: 3 tracks.']);
  r = await run(packJS('pt-select-track'), {}, { track: 'Kick' });
  assert.deepStrictEqual(r.calls.find((c) => c.action === 'ui.click').target.within, 'Kick - * Track');
  assert.deepStrictEqual(r.calls.pop(), { action: 'state.set', key: 'protools.selectedTrack', value: 'Kick' });
  await assert.rejects(run(packJS('pt-select-track'), {}, { track: ' ' }), /Name the track/);

  // The counters: read the selection in the counter's mode, or in samples with the counter switched and switched back.
  const fields = { 'Main Counter': ' 1:02.500 ', 'Edit Selection Start': '1:00.000', 'Edit Selection End': '1:04.000', 'Edit Selection Length': '0:04.000' };
  r = await run(`
    const s = sf.ui.proTools.selectionGet();
    log(s.selectionStart, s.selectionLength, sf.ui.proTools.getCurrentTimecode().stringValue);
  `, { 'ui.getValue': (p) => fields[p.target.label] });
  assert.deepStrictEqual(r.logs, ['info: 1:00.000 0:04.000 1:02.500']);
  assert.deepStrictEqual(r.calls[0].target, { role: 'textField', label: 'Edit Selection Start', window: 'Edit: *' });
  const samples = { 'Edit Selection Start': '2646000', 'Edit Selection End': '2822400', 'Edit Selection Length': '176400', 'Main Counter': '2700000' };
  r = await run(`
    const s = sf.ui.proTools.selectionGetInSamples();
    log(typeof s.selectionStart, s.selectionStart + s.selectionLength);
    sf.ui.proTools.selectionSetInSamples({ selectionStart: s.selectionStart - 44100, selectionLength: 57 });
  `, { 'ui.getValue': (p) => samples[p.target.label], 'menu.isChecked': (p) => p.path[2] === 'Min:Secs' });
  assert.deepStrictEqual(r.logs, ['info: number 2822400']);
  const menus = r.calls.filter((c) => c.action === 'menu.click').map((c) => c.path[2]);
  assert.deepStrictEqual(menus, ['Samples', 'Min:Secs', 'Samples', 'Min:Secs'], 'Samples for each, then back to Min:Secs');
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'ui.click').map((c) => c.target.label), ['Edit Selection Start', 'Edit Selection Length']);
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'keys.type').map((c) => c.text), ['2601900', '57']);
  // mainCounterDoWithValue restores the mode even when the action throws; mainCounterSetValue reports the old mode.
  r = await run(`
    log(sf.ui.proTools.mainCounterSetValue({ targetValue: "Bars|Beats" }).oldValue);
    sf.ui.proTools.mainCounterDoWithValue({ targetValue: "Timecode", action: () => { throw new Error("inside"); } }, (e) => log(e.message));
  `, { 'menu.isChecked': (p) => p.path[2] === 'Samples' });
  assert.deepStrictEqual(r.logs, ['info: Samples', 'info: inside']);
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'menu.click').map((c) => c.path[2]), ['Bars|Beats', 'Timecode', 'Samples']);
  await assert.rejects(run('sf.ui.proTools.mainCounterSetValue({ targetValue: "Beats" });'), /no mode "Beats"/);
  await assert.rejects(run('sf.ui.proTools.selectionSetInSamples({ selectionStart: 1.5 });', { 'menu.isChecked': true }), /whole number of samples/);

  // For each selected clip, against a simulated timeline: the counter fields hold the selection, typing into a field
  // and pressing Return sets it, and Control-Tab selects the next clip after the selection's start.
  const timeline = (clips, sel) => {
    let field = null, typed = '';
    const names = { 'Edit Selection Start': 'start', 'Edit Selection End': 'end', 'Edit Selection Length': 'length' };
    return {
      sel,
      'menu.isChecked': (p) => p.path[2] === 'Samples',
      'ui.getValue': (p) => names[p.target.label] === 'length' ? String(sel.end - sel.start) : names[p.target.label] ? String(sel[names[p.target.label]]) : '0',
      'ui.click': (p) => { field = names[p.target.label]; typed = ''; return true; },
      'keys.type': (p) => { typed += p.text; return true; },
      'keys.press': (p) => {
        if (p.key === 'return' && field) { const v = Number(typed); if (field === 'length') sel.end = sel.start + v; else { sel[field] = v; if (sel.end < sel.start) sel.end = sel.start; } field = null; }
        if (p.key === 'ctrl+tab') { const next = clips.find(([a]) => sel.start === sel.end ? a >= sel.start : a > sel.start); if (next) { sel.start = next[0]; sel.end = next[1]; } }
        return true;
      },
    };
  };
  const sim = timeline([[0, 1000], [1500, 3000], [3000, 3010], [4000, 5000], [6000, 7000]], { start: 0, end: 4500 });
  r = await run(`
    const seen = [];
    const res = sf.ui.proTools.clipDoForEachSelectedClip({ minimumLength: 100, action: (c) => { seen.push(c.index + ":" + c.start + "-" + c.end); sf.ui.proTools.selectionSetInSamples({ selectionLength: 1, skipCounter: true }); } });
    log(seen.join(" "), res.clipCount);
  `, sim);
  assert.deepStrictEqual(r.logs, ['info: 0:0-1000 1:1500-3000 2:4000-5000 3'], 'the 10-sample clip is skipped; the clip after the selection is not');
  assert.deepStrictEqual(sim.sel, { start: 0, end: 4500 }, 'the selection is put back');
  await assert.rejects(run('sf.ui.proTools.clipDoForEachSelectedClip({ action: () => {} });', timeline([], { start: 5, end: 5 })), /Select the clips first/);
  const stuck = timeline([[0, 1000]], { start: 0, end: 9000 });
  r = await run('log(sf.ui.proTools.clipDoForEachSelectedClip({ action: () => {} }).clipCount);', stuck);
  assert.deepStrictEqual(r.logs, ['info: 1'], 'stops when Control-Tab finds no next clip');
  // The whole track, from the session start, and clipDoForEachClip with a scope.
  const track = timeline([[0, 1000], [1500, 3000], [3000, 3010], [4000, 5000], [6000, 7000]], { start: 1600, end: 1700 });
  r = await run(`
    const seen = [];
    log(sf.ui.proTools.clipDoForEachClipInTrack({ minimumLength: 100, action: (c) => seen.push(c.start) }).clipCount, seen.join(" "));
    log(sf.ui.proTools.clipDoForEachClip({ scope: "InTrack", action: () => {} }).clipCount);
    log(sf.ui.proTools.clipDoForEachClip({ action: () => {} }).clipCount);
    let n = 0;
    const res = sf.ui.proTools.clipDoForEachClipInTrack({ onError: "Continue", action: () => { n += 1; if (n === 2) throw new Error("no fades here"); } });
    log(res.success, res.clipCount);
  `, track);
  // InSelection from inside a clip finds none here: the simulated Control-Tab goes to the next clip's start.
  // What Pro Tools selects from the middle of a clip is for the first Mac run.
  assert.deepStrictEqual(r.logs, ['info: 4 0 1500 4000 6000', 'info: 5', 'info: 0', 'warn: clipDoForEachClipInTrack: no fades here', 'info: true 5'], r.logs.join('\n'));
  assert.deepStrictEqual(track.sel, { start: 1600, end: 1700 }, 'the selection is put back');
  await assert.rejects(run('sf.ui.proTools.clipDoForEachClip({ scope: "InSession", action: () => {} });', timeline([], { start: 0, end: 0 })), /scope "InSelection" or "InTrack"/);

  // Nudge, grid and a selection in timecode.
  const nudge = { scale: 'Samples', grid: '', value: '1000', typed: '' };
  r = await run(`
    const res = sf.ui.proTools.nudgeSet({ value: "00:00:00:01.00" });
    sf.ui.proTools.gridSet({ gridValueName: "1/16 note" });
    log(res.success, res.value);
    log(sf.ui.proTools.nudgeSet({ value: "1", onError: "Continue" }).success);
    sf.ui.proTools.selectionSetTimecode({ selectionLength: "00:00:03:00" });
  `, {
    'ui.exists': (p) => p.target.label === 'Grid/Nudge Cluster',
    'ui.select': (p) => { if (p.target.label === 'Nudge value') nudge.scale = p.value; else nudge.grid = p.value; return true; },
    'ui.click': () => { nudge.typed = ''; return true; },
    'keys.type': (p) => { nudge.typed += p.text; return true; },
    'keys.press': (p) => { if (p.key === 'return' && nudge.typed) nudge.value = nudge.typed; return true; },
    'ui.getValue': (p) => (p.target.within === 'Grid/Nudge Cluster' ? nudge.value : '0'),
    'menu.isChecked': (p) => p.path[2] === 'Samples',
  });
  assert.deepStrictEqual(r.logs, ['info: true 00:00:00:01.00', 'info: true'], r.logs.join('\n'));
  assert.deepStrictEqual([nudge.scale, nudge.grid], ['Samples', '1/16 note'], 'a bare number is in samples');
  assert.ok(r.calls.some((c) => c.action === 'menu.click' && c.path[2] === 'Timecode'), 'selectionSetTimecode switches to Timecode');
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'menu.click').map((c) => c.path[2]), ['Timecode', 'Samples'], 'and back');

  // Memory locations: go by delta from the current one, create with a number and name, the window, and a fetch.
  const memTable = {
    columns: ['Numeration', 'Name', 'Main Counter'],
    rows: [3, 1, 2].map((n) => ({ cells: [String(n), 'M' + n, n + '|1|000'], selected: n === 2, values: { Numeration: String(n), Name: 'M' + n, 'Main Counter': n + '|1|000' } })),
  };
  r = await run(`
    sf.ui.proTools.memoryLocationsGotoDelta({ delta: 1 });
    sf.ui.proTools.memoryLocationsGoto({ memoryLocationNumber: 7 });
    log(sf.ui.proTools.memoryLocationsGotoDelta({ delta: -2, onError: "Continue" }).error);
    sf.ui.proTools.memoryLocationsCreate({ memoryLocationNumber: 9, name: "Bridge" });
    log(JSON.stringify(sf.proTools.memoryLocationsFetch().collection.List.map((m) => [m.number, m.name, m.mainCounterValue])));
    let ran = 0;
    sf.ui.proTools.memoryLocationsEnsureWindow({ action: () => { ran += 1; }, restoreWindowOpenState: true });
    sf.ui.proTools.memoryLocationsShowWindow();
    log(ran);
  `, { 'window.list': ['Edit: Song'], 'ui.table': memTable });
  assert.deepStrictEqual(r.logs, ["info: There's no location before the first one.", 'info: [[3,"M3","3|1|000"],[1,"M1","1|1|000"],[2,"M2","2|1|000"]]', 'info: 1'], r.logs.join('\n'));
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'keys.press').map((c) => c.key),
    ['num.', 'num3', 'num.', 'num.', 'num7', 'num.', 'enter'], 'delta 1 from location 2 is 3, in number order; Create presses keypad Enter');
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'ui.setValue').map((c) => [c.target.index, c.value]), [[0, '9'], [1, 'Bridge']]);
  assert.deepStrictEqual(r.calls.find((c) => c.action === 'ui.click').target, { role: 'button', label: 'OK', window: 'New Memory Location' });
  // EnsureWindow with restoreWindowOpenState opens and closes it; ShowWindow leaves it open.
  assert.deepStrictEqual(r.calls.filter((c) => /^(menu\.click|window\.close)$/.test(c.action)).map((c) => c.action).slice(-3), ['menu.click', 'window.close', 'menu.click']);
  // extendSelection: the selection grows to take in the location the keypad recalls (marker 3 at 9000 samples).
  const ext = timeline([], { start: 100, end: 200 });
  let digits = '';
  const keypad = ext['keys.press'];
  ext['keys.press'] = (p) => {
    if (p.key === 'num.') { if (digits) { const at = { 1: 50, 2: 5000, 3: 9000 }[digits]; ext.sel.start = ext.sel.end = at; digits = ''; } else digits = ''; return true; }
    if (/^num[0-9]$/.test(p.key)) { digits += p.key.slice(3); return true; }
    return keypad(p);
  };
  r = await run('sf.ui.proTools.memoryLocationsGoto({ memoryLocationNumber: 3, extendSelection: true });', ext);
  assert.deepStrictEqual(ext.sel, { start: 100, end: 9000 }, 'from the selection start to the location');
  r = await run('sf.ui.proTools.memoryLocationsGoto({ memoryLocationNumber: 1, extendSelection: true });', ext);
  assert.deepStrictEqual(ext.sel, { start: 50, end: 9000 }, 'a location before the selection moves its start');
  Object.assign(ext, { 'window.list': ['Edit: Song'], 'ui.table': memTable });
  ext.sel.start = ext.sel.end = 6000;
  r = await run('sf.ui.proTools.memoryLocationsGotoDelta({ delta: -1, extendSelection: true });', ext);
  assert.deepStrictEqual(ext.sel, { start: 50, end: 6000 }, 'the current row is location 2, so -1 is location 1, at 50 samples');

  // Surfaces: a SoundFlow surface ID names a SonicFlow surface by its last part; state is surface.<id>.<key>.
  r = await run(`
    const s = sf.surfaces.get("user:abc123:vocal-booth");
    s.defaultInstance.setState({ take: 3, talkback: true });
    s.defaultInstance.setDefaultState({ take: 1, artist: "Sam" });
    log(s.surfaceId, s.getAllLoadedInstances().length, s.defaultInstance.state.take);
    s.defaultInstance.show({ device: sf.devices.mobile.getByName("Booth iPad") });
    event.surface.setFormStateIn("bar", "17");
  `, {}, { triggerSurface: 'mix-remote' });
  assert.deepStrictEqual(r.state, { 'surface.vocal-booth.take': 3, 'surface.vocal-booth.talkback': true, 'surface.vocal-booth.artist': 'Sam', 'surface.mix-remote.bar': '17' },
    'setDefaultState leaves keys that are set; event.surface is the surface the command ran from');
  assert.deepStrictEqual(r.logs, ['info: vocal-booth 1 3']);
  assert.deepStrictEqual(r.calls.find((c) => c.action === 'deck.show'), { action: 'deck.show', deck: 'vocal-booth', device: 'Booth iPad' });
  await assert.rejects(run('sf.surfaces.get("x").defaultInstance.hide();'), /Hiding a surface/);

  // AudioSuite by category goes through the AudioSuite menu; without one, through Pro Tools Search.
  r = await run(`
    const win = sf.ui.proTools.audioSuiteOpenPlugin({ category: "Other", name: "Gain" }).window;
    win.audioSuiteRender();
  `);
  assert.deepStrictEqual(r.calls.map((c) => c.action), ['menu.click', 'wait.window', 'ui.click', 'wait.time', 'wait.noDialog']);
  assert.deepStrictEqual(r.calls[0].path, ['AudioSuite', 'Other', 'Gain']);
  assert.strictEqual(r.calls[1].title, 'Audio*Suite: Gain*');
  assert.deepStrictEqual(r.calls[2].target, { role: 'button', label: 'Render', window: 'Audio*Suite: Gain*' });
  r = await run('sf.ui.proTools.audioSuiteOpenPlugin({ name: "Reverse" });', { 'menu.click': new Error('No such menu item') });
  assert.deepStrictEqual(r.calls.map((c) => [c.action, c.key || c.text]), [
    ['menu.click', undefined], ['keys.press', 'ctrl+shift+s'], ['wait.time', undefined], ['keys.type', 'Reverse'],
    ['wait.time', undefined], ['keys.press', 'return'], ['wait.window', undefined]]);
  r = await run('sf.ui.proTools.getAudioSuiteWindow("Normalize").audioSuiteRender({ waitForRenderEnd: false });');
  assert.deepStrictEqual(r.calls.map((c) => c.action), ['ui.click']);
  await assert.rejects(run('sf.ui.proTools.audioSuiteOpenPlugin({ category: "Other" });'), /needs the plug-in's name/);
  await assert.rejects(run('sf.ui.proTools.firstAudioSuiteWindow.audioSuiteSetOptions({});'), /audioSuiteSetOptions/);

  // selectedTracks as one object, tools and edit modes through their default keys, and the Memory Locations window.
  r = await run(`
    const sel = sf.ui.proTools.selectedTracks;
    log(sel.names.join("|"), sel.count, sel.trackHeaders.length, sel.firstTrack.normalizedTrackName);
    sf.ui.proTools.toolsSelect({ tool: "Grabber" });
    sf.ui.proTools.toolsSelect({ tool: "Smart Tool" });
    sf.ui.proTools.editModeSet({ mode: "Slip" });
    log(sf.ui.proTools.editModeSet({ mode: "Grid", action: "Toggle", onError: "Continue" }).error);
    log(sf.ui.proTools.toolsSelect({ tool: "Hand", onError: "Continue" }).error);
    sf.ui.proTools.memoryLocationsWindow.elementWaitFor();
  `, { 'ui.list': lists });
  assert.deepStrictEqual(r.logs, ['info: Lead Vox|BV 1 2 2 Lead Vox',
    "info: editModeSet with action Toggle isn't supported in SonicFlow yet. Only Enable is supported: it chooses the mode.",
    'info: toolsSelect with tool "Hand" isn\'t supported in SonicFlow yet. Use Zoomer, Trim, Selector, Grabber, Scrubber, Pencil or Smart.'], r.logs.join('\n'));
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'keys.press').map((c) => c.key), ['cmd+4', 'cmd+7', 'opt+2']);
  assert.ok(r.calls.some((c) => c.action === 'wait.window' && c.title === 'Memory Locations'));

  // Confirmation dialogs: whichever dialog is open with a button, under either name.
  let dialogUp = 0;
  r = await run(`
    const d = sf.ui.proTools.confirmationDialog;
    d.elementWaitFor({ timeout: 2000 });
    d.buttons.whoseTitle.is("Remove").first.elementClick();
    sf.ui.proTools.confirmationButtonDialog.okButton.elementClick();
    d.elementWaitFor({ waitType: "Disappear" });
    log(sf.ui.proTools.confirmationDialog.exists);
  `, { 'ui.exists': () => (dialogUp += 1) > 1 });
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'ui.click').map((c) => [c.target.label, c.target.window]), [['Remove', '@dialog'], ['OK', '@dialog']]);
  assert.ok(r.calls.some((c) => c.action === 'wait.noDialog'), 'Disappear waits for no dialog');
  assert.deepStrictEqual(r.logs, ['info: true']);

  // Track inserts and sends: the selector by the path's last item, for one track or every selected one.
  const slotValue = (p) => (p.target.label === 'Insert selector D' && p.target.within !== 'Lead Vox - * Track' ? 'unassigned'
    : { 'Insert Assignment B': 'open', 'Insert Assignment C': 'bypassed', 'Insert selector D': 'EQ3 7-Band' }[p.target.label] || 'unassigned');
  r = await run(`
    const t = sf.ui.proTools.selectedTrack;
    t.trackInsertOrSendSelect({ insertOrSend: "Insert", pluginNumber: 4, pluginPath: ["plug-in", "EQ", "EQ3 7-Band (mono)"], selectForAllSelectedTracks: true, skipWhenValueIs: "EQ3 7-Band" });
    t.trackInsertOrSendSelect({ insertOrSend: "Send", pluginNumber: 1, pluginPath: ["bus", "Verb (Stereo)"] });
    t.trackInsertToggleShow({ insertNumber: 2, targetValue: "Enable" });
    t.trackInsertToggleShow({ insertNumber: 2, targetValue: "Disable" });
    t.trackInsertToggleBypass({ insertNumber: 3, targetValue: "Enable" });
    t.trackInsertToggleBypass({ insertNumber: 1 });
    t.insertButtons[4].elementClick();
    log(t.sendSelectorButtons.length, t.insertSelectorButtons[9].title.value);
    log(t.trackInsertToggleShow({ insertNumber: 11, onError: "Continue" }).error);
  `, { 'ui.list': lists, 'ui.getValue': slotValue, 'ui.popUpFind': ['bus', 'Verb (Stereo)'] });
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'ui.popUpFind').map((c) => [c.target.within, c.target.label, c.name, c.replace]), [
    ['BV 1 - * Track', 'Insert selector D', 'EQ3 7-Band (mono)', true],
    ['Lead Vox - * Track', 'Send selector A', 'Verb (Stereo)', true]], 'Lead Vox already has EQ3 on D, so only BV 1 gets it');
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'ui.click').map((c) => [c.target.label, c.modifiers || '']), [
    ['Insert Assignment B', ''], ['Insert Assignment A', 'cmd'], ['Insert Assignment E', '']]);
  assert.deepStrictEqual(r.logs, ['info: 10 Insert selector J', "info: trackInsertToggleShow's insertNumber needs a number from 1 to 10."]);

  // Start and end of the selection: each action sees a markLength selection at that end, then the selection is back.
  const edges = timeline([], { start: 1000, end: 5000 });
  r = await run(`
    const at = () => { const s = sf.ui.proTools.selectionGetInSamples({ skipCounter: true }); return s.selectionStart + "-" + s.selectionEnd; };
    sf.ui.proTools.selectionDoStartAndEndOfSelection({ markLength: 10, doStartAction: () => log("start " + at()), doEndAction: () => log("end " + at()) });
    log("after " + at());
    log(sf.ui.proTools.selectionGetInfo().isEmpty);
    try { sf.ui.proTools.selectionGetInfo().hasFullClip; } catch (e) { log(e.message); }
  `, Object.assign(edges, { 'menu.isEnabled': (p) => p.path.join('>') === 'Edit>Trim Clip>To Selection' }));
  assert.deepStrictEqual(r.logs, ['info: start 1000-1010', 'info: end 4990-5000', 'info: after 1000-5000', 'info: false',
    "info: selectionGetInfo's hasFullClip isn't supported in SonicFlow yet. Only isEmpty is read so far, from Edit > Trim Clip > To Selection."], r.logs.join('\n'));

  // Copy inserts: from the first selected track's used inserts to the same slots on the others, by name.
  const copyJS = packScript('pt-copy-inserts');
  const insertsOn = (p) => {
    const vox = p.target.within === 'Lead Vox - * Track';
    if (/Insert Assignment [AC]$/.test(p.target.label)) return vox ? 'open' : (p.target.label.endsWith('C') ? 'bypassed' : 'unassigned');
    if (p.target.label === 'Insert selector A') return vox ? 'EQ3 7-Band ' : '';
    if (p.target.label === 'Insert selector C') return vox ? 'Dyn3 Compressor/Limiter' : 'Trim';
    return 'unassigned';
  };
  r = await run(copyJS, { 'ui.list': lists, 'ui.getValue': insertsOn, 'ui.popUpFind': ['plugin', 'EQ3 7-Band (mono)'] }, { replace: false });
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'ui.popUpFind').map((c) => [c.target.within, c.target.label, c.name, c.replace]),
    [['BV 1 - * Track', 'Insert selector A', 'EQ3 7-Band', false]]);
  assert.deepStrictEqual(r.logs, ['info: BV 1 already has a plug-in on insert C; left as it is.', 'info: Copied 1 insert from Lead Vox.']);
  r = await run(copyJS, { 'ui.list': lists, 'ui.getValue': insertsOn, 'ui.popUpFind': [] }, { replace: true });
  assert.strictEqual(r.calls.filter((c) => c.action === 'ui.popUpFind').length, 2);
  await assert.rejects(run(copyJS, { 'ui.list': (p) => p.target.within === 'Track List' ? [{ role: 'AXButton', title: 'Selected. Lead Vox' }] : [] }), /Select the track to copy from first/);

  // Freeze chooses Freeze or Unfreeze, whichever Track menu item is there and enabled.
  r = await run(packScript('pt-freeze'), { 'menu.isEnabled': (p) => (p.path[1] === 'Unfreeze' ? true : new Error('No such menu item')) });
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'menu.click').map((c) => c.path), [['Track', 'Unfreeze']]);
  await assert.rejects(run(packScript('pt-freeze'), { 'menu.isEnabled': false }), /greyed out/);

  // Up to this insert: a right-click on the insert, choosing the item; the selector is tried when the assignment button has no menu.
  r = await run(packScript('pt-freeze-up-to-insert'), { 'ui.list': lists, 'ui.rightClick': (p) => (p.target.label === 'Insert selector C' ? 'ok' : new Error("The menu item isn't there.")) }, { insert: 3 });
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'ui.rightClick').map((c) => [c.target.label, c.target.within, c.item]), [
    ['Insert Assignment C', 'Lead Vox - * Track', ['Freeze Up To This Insert']], ['Insert selector C', 'Lead Vox - * Track', ['Freeze Up To This Insert']]]);
  assert.deepStrictEqual(r.logs, ['info: Chose Freeze Up To This Insert on insert 3 of Lead Vox.']);
  await assert.rejects(run(packScript('pt-commit-up-to-insert'), { 'ui.list': lists, 'ui.rightClick': new Error('no') }, { insert: 7 }), /Commit Up To This Insert on insert 7.*Inserts F-J/);
  await assert.rejects(run(packScript('pt-commit-up-to-insert'), { 'ui.list': lists }, { insert: 11 }), /from 1 to 10/);
  // Commit with settings: both pop-ups by order, each checkbox that's there, then OK.
  const commitList = (p) => (p.target.role === 'popUpButton' ? [{}, {}] : lists(p));
  r = await run(packScript('pt-commit-settings'), { 'ui.list': commitList, 'menu.isEnabled': true, 'ui.exists': (p) => p.target.label !== 'Offline' },
    { commit: 'Edit Selection', source: 'Do Nothing', consolidate: true, volumeMute: false, pan: false, sends: true, groups: true, insertAfter: true, offline: true });
  const commitCalls = r.calls.filter((c) => ['menu.click', 'ui.click', 'ui.setValue', 'wait.element'].includes(c.action));
  assert.deepStrictEqual(commitCalls.map((c) => [c.action, c.path || c.target.label || c.target.index || 0, c.value]), [
    ['menu.click', ['Track', 'Commit...'], undefined],
    ['ui.setValue', 0, 'Edit Selection'], ['ui.setValue', 1, 'Do Nothing'],
    ['ui.setValue', 'Consolidate Clips', true], ['ui.setValue', 'Volume and Mute', false], ['ui.setValue', 'Pan', false],
    ['ui.setValue', 'Sends', true], ['ui.setValue', 'Group Assignments', true], ['ui.setValue', 'Insert After Last Selected Track', true],
    ['ui.click', 'OK', undefined]]);
  assert.ok(r.calls.some((c) => c.action === 'wait.window' && c.title === 'Commit Tracks'), r.calls.map((c) => c.action).join());
  assert.ok(r.logs.includes("info: Offline isn't in this Commit Tracks window, so it was left as it is."), r.logs.join('\n'));
  await assert.rejects(run(packScript('pt-commit-settings'), { 'menu.isEnabled': false }), /greyed out/);
  // popupMenuSelect with isRightClick opens the control's context menu and chooses the path.
  r = await run('sf.ui.proTools.mainWindow.groups.whoseTitle.is("Bass - Audio Track ").first.popupButtons.first.popupMenuSelect({ isRightClick: true, menuPath: ["Commit..."] });');
  assert.deepStrictEqual([r.calls[0].action, r.calls[0].item], ['ui.rightClick', ['Commit...']]);

  // sf.app.proTools sends Avid's scripting SDK commands, camelCase in and out; onError still works.
  r = await run(`
    sf.app.proTools.selectTracksByName({ trackNames: ["Vox", "Gtr"], selectionMode: "Replace" });
    const s = sf.app.proTools.getSessionName();
    log(s.sessionName, s.success);
    const t = sf.app.proTools.setTrackMuteState({ trackNames: ["Nope"], enabled: true, onError: "Continue" });
    log(t.success, t.error);
  `, { 'ptsl.send': (p) => (p.command === 'getSessionName' ? { session_name: 'Song 1' } : p.command === 'setTrackMuteState' ? new Error("Pro Tools couldn't find that track.") : {}) });
  assert.deepStrictEqual(r.calls, [
    { action: 'ptsl.send', command: 'selectTracksByName', body: { trackNames: ['Vox', 'Gtr'], selectionMode: 'Replace' } },
    { action: 'ptsl.send', command: 'getSessionName', body: {} },
    { action: 'ptsl.send', command: 'setTrackMuteState', body: { trackNames: ['Nope'], enabled: true } },
  ]);
  assert.deepStrictEqual(r.logs, ['info: Song 1 true', "info: false Pro Tools couldn't find that track."]);
  r = await run('sf.app.proTools.invalidate(); log(sf.app.proTools.getSessionPath().sessionPath);',
    { 'ptsl.send': () => ({ session_path: '/Sessions/Song 1' }) });
  assert.deepStrictEqual(r.calls, [{ action: 'ptsl.send', command: 'GetSessionPath', body: {} }], 'invalidate sends nothing');
  assert.deepStrictEqual(r.logs, ['info: /Sessions/Song 1']);

  // SoundFlow's own lists and helpers on sf.app.proTools, as current forum scripts use them. A stand-in Pro Tools
  // answers with either set of Avid's enum names, and leaves out attributes that are false.
  const session = (counter) => {
    const sent = [];
    return { sent, 'ptsl.send': (p) => {
      sent.push([p.command, p.body]);
      if (p.command === 'GetTrackList') return { track_list: [
        { name: 'Vox', type: 'AudioTrack', format: 'TF_Stereo', color: '#ff112233', parent_folder_name: 'Band', track_attributes: { is_selected: 'SetExplicitly', is_muted: true, is_hidden: 'None' } },
        { name: 'Gtr', type: 'TType_Audio', format: 'TFormat_Mono', track_attributes: { is_hidden: 'SetImplicitly' } },
        { name: 'Band', type: 'TT_RoutingFolder', format: 'TF_Stereo', track_attributes: { is_open: true } }] };
      if (p.command === 'GetMainCounterFormat') return { current_setting: counter.now };
      if (p.command === 'SetMainCounterFormat') { counter.now = p.body.time_scale; return {}; }
      if (p.command === 'GetMemoryLocations') return { memory_locations: [
        { number: 1, name: 'Verse', start_time: counter.now === 'Samples' ? '48000' : '01:00:01:00', track_name: 'Markers' },
        { number: 7, name: 'Chorus', start_time: counter.now === 'Samples' ? '96000' : '01:00:02:00' }] };
      if (p.command === 'GetSessionPath') return { session_path: { path: '/S/Song 1/Song 1.ptx' } };
      if (p.command === 'GetSessionName') return new Error('No session is open.');
      return {};
    } };
  };
  let answers = session({ now: 'TimeCode' });
  r = await run(`
    const tracks = sf.app.proTools.tracks.invalidate().allItems;
    log(tracks.filter((t) => t.type === "Audio").map((t) => t.name).join());
    log(tracks.filter((t) => t.type.endsWith("Folder") && t.isOpen).map((t) => t.name).join());
    log(tracks.filter((t) => !t.isHidden && t.isSelected).map((t) => t.name).join(), tracks[0].isMuted, tracks[1].isMuted);
    log(tracks[0].format, tracks[1].format, tracks[0].parentFolderName);
    const p = sf.app.proTools.getSessionPath().sessionPath;
    log(p.split("/").pop(), p.path, sf.app.proTools.hasOpenSession);
  `, answers);
  assert.deepStrictEqual(r.logs, ['info: Vox,Gtr', 'info: Band', 'info: Vox true false', 'info: TFStereo TFMono Band', 'info: Song 1.ptx /S/Song 1/Song 1.ptx false']);
  // "Go to the closest marker", from the forum: samples need the main counter, which goes back afterwards.
  answers = session({ now: 'TimeCode' });
  r = await run(`
    const near = sf.app.proTools.memoryLocations.invalidate().allItems.map((m) => ({ number: m.number, name: m.name, d: Math.abs(m.startTimeInSamples - 90000) })).sort((a, b) => a.d - b.d);
    log(near[0].name);
    sf.app.proTools.selectMemoryLocation({ number: near[0].number });
  `, answers);
  assert.deepStrictEqual(r.logs, ['info: Chorus']);
  assert.deepStrictEqual(answers.sent.map((c) => c[0]), ['GetMemoryLocations', 'GetMainCounterFormat', 'SetMainCounterFormat', 'GetMemoryLocations', 'SetMainCounterFormat', 'selectMemoryLocation']);
  assert.deepStrictEqual(answers.sent[4][1], { time_scale: 'TimeCode' });
  answers = session({ now: 'Samples' });
  await run(`
    sf.app.proTools.renameTrack({ oldName: "Vox", newName: "Lead" });
    sf.app.proTools.setMainCounterFormat({ value: "TimeCode" });
    sf.app.proTools.clearSpecial({ automationData: "AllAutomation" });
    sf.app.proTools.importAudio({ sourcePaths: ["/a.wav"], audioFileHandling: "CopyAudio", location: "SessionStart", destination: "NewTrack" }, "Import of audio files failed.");
    sf.ui.proTools.trackShowByName({ names: ["Gtr"] });
    sf.ui.proTools.trackVisibilityHideSelected();
  `, answers);
  assert.deepStrictEqual(answers.sent, [
    ['RenameTargetTrack', { current_name: 'Vox', new_name: 'Lead' }],
    ['SetMainCounterFormat', { time_scale: 'TimeCode' }],
    ['ClearSpecial', { automation_data_option: 'All_Automation' }],
    ['Import', { import_type: 'Audio', audio_data: { file_list: ['/a.wav'], audio_operations: 'CopyAudio', audio_destination: 'MD_NewTrack', audio_location: 'ML_SessionStart' } }],
    ['setTrackHiddenState', { trackNames: ['Gtr'], enabled: false }],
    ['GetTrackList', answers.sent[5][1]],
    ['setTrackHiddenState', { trackNames: ['Vox'], enabled: true }]]);
  // The Track List's pop-up menu: show first, then hide the rest; an item it doesn't know stops with advice.
  answers = session({ now: 'Samples' });
  await run('sf.ui.proTools.trackListMenu({ menuItemName: "Show Only Selected Tracks" });', answers);
  const hides = answers.sent.filter((c) => c[0] === 'setTrackHiddenState').map((c) => c[1]);
  assert.deepStrictEqual(hides[0], { trackNames: ['Vox'], enabled: false });
  assert.ok(hides[1].enabled && hides[1].trackNames.includes('Gtr') && !hides[1].trackNames.includes('Vox'));
  answers = session({ now: 'Samples' });
  await run('sf.ui.proTools.trackOpenListPopupMenu().popupMenu.menuClickPopupMenu({ menuPath: ["Hide", "Audio Tracks"] });', answers);
  assert.ok(answers.sent.pop()[1].trackNames.includes('Vox'));
  await assert.rejects(run('sf.ui.proTools.trackListMenu({ menuItemName: "Sort by Name" });', answers), /Sort by Name isn't supported/);
  await assert.rejects(run('sf.app.proTools.importAudio({ sourcePaths: ["/a.wav"] }, "Import failed.");', { 'ptsl.send': new Error('no') }), /^Error: Import failed\.$/);
  r = await run('log(sf.ui.proTools.isPlaying);', { 'ptsl.send': { current_setting: 'TState_TransportPlaying' } });
  assert.deepStrictEqual(r.logs, ['info: true']);
  r = await run('log(sf.ui.proTools.isPlaying);', { 'ptsl.send': { current_setting: 'TS_TransportStopped' } });
  assert.deepStrictEqual(r.logs, ['info: false']);
  await assert.rejects(run('sf.ui.proTools.trackMakeCoffee();'), /sf\.ui\.proTools\.trackMakeCoffee isn't supported/);

  // Regular expressions and a second text filter list the controls, then check each one.
  const found = [{ role: 'AXButton', title: 'Bus 1' }, { role: 'AXButton', title: 'Bus 12' }, { role: 'AXButton', title: 'Out 12' }];
  r = await run(`
    const b = sf.ui.proTools.mainWindow.buttons;
    b.whoseTitle.matches(/^bus \\d\\d$/i).first.elementClick();
    log(b.whoseTitle.startsWith("Bus").whoseTitle.endsWith("2").first.title.value, b.whoseTitle.matches(/^X/g).first.exists);
  `, { 'ui.list': found });
  assert.deepStrictEqual(r.calls.find((c) => c.action === 'ui.click').target, { role: 'button', index: 1 });
  assert.deepStrictEqual(r.logs, ['info: Bus 12 false']);
  await assert.rejects(run('sf.ui.proTools.mainWindow.buttons.whoseTitle.matches(/^X/).first.elementClick();', { 'ui.list': found }), /No control matches title \/\^X\//);
  await assert.rejects(run('sf.ui.proTools.mainWindow.buttons.whoseTitle.matches(/^X/).first.elementWaitFor({ timeout: 1 });', { 'ui.list': found }), /No control matched title/);
  const open = { 'window.list': ['Reverb', 'Mix: Song 1', 'Bounce Mix'] };
  r = await run(`
    const w = sf.ui.proTools.windows.whoseTitle.matches(/^Bounce/).first;
    w.elementWaitFor();
    w.buttons.whoseTitle.is("Bounce").first.elementClick();
    log(sf.ui.proTools.mainWindow.title.invalidate().value, sf.ui.proTools.focusedWindow.title.value);
    sf.ui.proTools.dialogWaitForManual({ dialogTitle: "Bounce Mix", timeout: -1 }).dialog.buttons.whoseTitle.is("Cancel").first.elementClick();
  `, open);
  assert.deepStrictEqual(r.logs, ['info: Mix: Song 1 Reverb']);
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'ui.click').map((c) => c.target.window), ['Bounce Mix', 'Bounce Mix']);
  assert.strictEqual(r.calls.find((c) => c.action === 'wait.window').timeoutMs, 86400000);
  // Pop-up menus: held keys, items picked by a function, the whole list, and a control's place on screen.
  r = await run('sf.ui.proTools.mainWindow.popupButtons.first.popupMenuSelect({ menuPath: ["A"], isOption: true, isShift: true });');
  assert.deepStrictEqual(r.calls, [{ action: 'ui.setValue', app: pt, target: { role: 'popUpButton' }, value: 'A', modifiers: 'shift+opt' }]);
  const outputs = { 'ui.popUpItems': [{ path: ['bus', 'Bus 1 → Aux 1'], checked: true }, { path: ['bus', 'Bus 2 → Aux 2'] }, { path: ['no output'], enabled: false }] };
  r = await run(`
    const out = sf.ui.proTools.mainWindow.popupButtons.whoseTitle.is("Audio Output Path selector").first;
    out.popupMenuSelect({ menuSelector: items => items.filter(i => i.path.slice(-1).join().split(' → ')[0] === 'Bus 2')[0] });
    const all = out.popupMenuFetchAllItems().menuItems;
    log(all.length, all[0].isMenuChecked, all[2].isEnabled, all.map(mi => mi.names[0]).join());
  `, outputs);
  assert.deepStrictEqual(r.calls.find((c) => c.action === 'ui.setValue').value, ['bus', 'Bus 2 → Aux 2']);
  assert.deepStrictEqual(r.logs, ['info: 3 true false bus,bus,no output']);
  // The same on a right-click menu.
  r = await run(`
    const name = sf.ui.proTools.mainWindow.popupButtons.whoseTitle.is("Vox").first;
    name.popupMenuSelect({ isRightClick: true, menuSelector: items => items.find(i => i.path[1] === 'Bus 2 → Aux 2') });
    log(name.popupMenuFetchAllItems({ isRightClick: true }).menuItems.length);
  `, outputs);
  assert.deepStrictEqual(r.calls.map((c) => [c.action, c.rightClick, c.item]), [['ui.popUpItems', true, undefined],
    ['ui.rightClick', undefined, ['bus', 'Bus 2 → Aux 2']], ['ui.popUpItems', true, undefined]]);
  r = await run('sf.file.delete({ path: "~/old.wav" });');
  assert.deepStrictEqual(r.calls, [{ action: 'files.trash', path: '~/old.wav' }]);
  await assert.rejects(run('sf.ui.proTools.mainWindow.popupButtons.first.popupMenuSelect({ menuSelector: items => items.find(i => i.path[0] === "x") });', outputs), /didn't return a menu item/);
  r = await run('const b = sf.ui.proTools.mainWindow.buttons.allItems[1]; log(b.frame.x + b.frame.w, b.position.y, b.isEnabled);',
    { 'ui.list': [{ title: 'A' }, { title: 'B', enabled: false, frame: { x: 10, y: 20, w: 30, h: 40 } }] });
  assert.deepStrictEqual(r.logs, ['info: 40 20 false']);
  assert.deepStrictEqual(r.calls[1], { action: 'ui.list', app: pt, target: { role: 'button' }, details: true });

  // Files: JSON keeps between runs, lists look in subfolders, and scripts that move or copy give both paths.
  r = await run(`
    sf.file.writeJson({ path: "~/a.json", json: { rate: 48 } });
    log(sf.file.readJson({ path: "~/a.json" }).json.rate, sf.file.readText({ path: "~/a.json" }).text.length);
    sf.file.directoryCreate({ path: "/x/Drums" });
    sf.file.move({ sourcePath: "/x/a.wav", destinationPath: "/x/Drums/a.wav" });
    log(sf.file.directoryGetFiles({ path: "/x", searchPattern: "*.wav", isRecursive: true }).paths.length);
  `, { 'files.readText': '{"rate":48}', 'files.list': ['/x/Drums/a.wav'] });
  assert.deepStrictEqual(r.logs, ['info: 48 11', 'info: 1']);
  assert.deepStrictEqual(r.calls.filter((c) => c.action !== 'files.readText'), [
    { action: 'files.writeText', path: '~/a.json', text: '{\n  "rate": 48\n}' },
    { action: 'files.createFolder', path: '/x/Drums' },
    { action: 'files.move', path: '/x/a.wav', to: '/x/Drums/a.wav' },
    { action: 'files.list', path: '/x', pattern: '*.wav', recursive: true }]);
  await assert.rejects(run('sf.file.readJson({ path: "a" });', { 'files.readText': '{oops' }), /isn't valid JSON/);
  // A copied file goes on the clipboard as a file, once it's there to copy.
  r = await run('sf.file.copyToClipboard({ path: "~/Bounces/a \\"1\\".wav" }); sf.file.copyToClipboard({ path: "/x/b.wav" });', { 'files.exists': true });
  assert.deepStrictEqual(r.calls.filter((c) => c.action === 'system.appleScript').map((c) => c.source), [
    'set the clipboard to (POSIX file ((POSIX path of (path to home folder)) & "Bounces/a \\"1\\".wav"))',
    'set the clipboard to (POSIX file "/x/b.wav")']);
  await assert.rejects(run('sf.file.copyToClipboard({ path: "/x/gone.wav" });', { 'files.exists': false }), /doesn't exist/);

  // Pickers: text from the script is quoted, a trailing slash goes, and Cancel stops the script quietly.
  r = await run('log(sf.interaction.selectFolder({ prompt: \'Pick "one" \\\\ now\' }).path);', { 'system.appleScript': '/Users/x/Stems/' });
  assert.deepStrictEqual(r.logs, ['info: /Users/x/Stems']);
  assert.ok(r.calls[0].source.includes('choose folder with prompt "Pick \\"one\\" \\\\ now"'), r.calls[0].source);
  await run('sf.interaction.selectFile();', { 'system.appleScript': new Error('execution error: User canceled. (-128)') }).then(() => assert.fail(), (e) => assert.strictEqual(e, 0));
  r = await run('log(sf.interaction.selectFromList({ items: ["44.1", "48"], prompt: "Rate" }).list[0]); log(sf.interaction.selectFromList({ items: ["A", "B"], allowMultipleSelections: true }).list.length);',
    { 'input.choose': '48', 'system.appleScript': 'A\nB' });
  assert.deepStrictEqual(r.logs, ['info: 48', 'info: 2']);
  r = await run('sf.ui.frontmostApp.menuClick({ menuPath: ["File", "Save"] }); log(sf.ui.finder.firstSelectedPath, sf.system.newGuid().guid.length);',
    { 'system.appleScript': (p) => (/frontmost/.test(p.source) ? 'com.apple.TextEdit' : '/Users/x/a.wav\n/Users/x/b.wav') });
  assert.strictEqual(r.calls.find((c) => c.action === 'menu.click').app, 'com.apple.TextEdit');
  assert.deepStrictEqual(r.logs, ['info: /Users/x/a.wav 36']);

  // The SonicFlow API still works alongside, and confirm works with await too.
  r = await run('if (await confirm("Go?")) await app("com.apple.finder").activate();', { 'input.confirm': new Error('No') });
  assert.deepStrictEqual(r.calls.map((c) => c.action), ['input.confirm']);
  console.log('soundflow compatibility tests passed');
})().catch((e) => { console.error(e); process.exit(1); });
