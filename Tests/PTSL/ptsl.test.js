// Runs SonicFlow's Pro Tools scripting-interface client against a stand-in Pro Tools: Node's own HTTP/2
// server without TLS, speaking gRPC with the request envelope decoded by hand. It checks the wire format,
// registration, re-registration after a "restart", errors, and the Pro Tools SDK steps.
// swift build && node Tests/PTSL/ptsl.test.js
const http2 = require('http2'), assert = require('assert'), path = require('path'), fs = require('fs'), os = require('os');
const { execFile, execFileSync } = require('child_process');
const cli = path.join(__dirname, '../../.build/debug/sonicflow-cli');

// Protobuf, just the envelope.
const varint = (b, i) => { let v = 0, s = 0, x; do { x = b[i.i++]; v += (x & 0x7f) * 2 ** s; s += 7; } while (x & 0x80); return v; };
function decode(b) {
  const f = {}, i = { i: 0 };
  while (i.i < b.length) {
    const key = varint(b, i), field = key >> 3, wire = key & 7;
    if (wire === 0) f[field] = varint(b, i);
    else if (wire === 2) { const n = varint(b, i); f[field] = b.subarray(i.i, i.i + n); i.i += n; }
    else throw new Error('wire type ' + wire);
  }
  return f;
}
const encVarint = (v) => { const out = []; while (v >= 0x80) { out.push((v & 0x7f) | 0x80); v = Math.floor(v / 128); } out.push(v); return out; };
const field = (n, wire, payload) => Buffer.from([...encVarint(n << 3 | wire), ...(wire === 2 ? [...encVarint(payload.length), ...payload] : encVarint(payload))]);
const str = (n, s) => (s ? field(n, 2, Buffer.from(s)) : Buffer.alloc(0));
function response(command, status, body, error) {
  const header = Buffer.concat([field(2, 0, command), field(3, 0, status), field(5, 0, 5)]);
  return Buffer.concat([field(1, 2, header), str(2, body), str(3, error)]);
}

// A session with a few tracks.
let sessionId = 'session-1', registrations = 0, open = true;
const seen = [];
const tracks = [
  { name: 'Lead Vox', type: 'TT_Audio', id: 'a1', index: 1, track_attributes: { is_selected: 'None', is_muted: 'None', is_soloed: 'None' } },
  { name: 'BGV 1', type: 'TT_Audio', id: 'a2', index: 2, track_attributes: { is_selected: 'SetExplicitly', is_muted: 'SetExplicitly', is_soloed: 'None' } },
  { name: 'Drums VCA', type: 'TT_Vca', id: 'v1', index: 3, track_attributes: { is_selected: 'None', is_muted: 'None', is_soloed: 'SetExplicitly' } },
];
const err = (type, message) => JSON.stringify({ errors: [{ command_error_type: type, command_error_message: message, is_warning: false }] });

// How the stand-in treats a mute or solo: 'now', 'late' (shown two track lists later), 'never' (accepted, not done)
// or 'unlisted' (done, but track lists are refused afterwards).
let playback = 'PM_Normal', exported = null, setting = 'now', late = null, refuseLists = false;
// The bounce queue's side: the open session's name, what was asked, and what goes wrong with which file.
let sessionPath = '/Sessions/Song 1/Song 1.ptx';
let openName = 'Song 1', queueLog = [], trouble = {};
function handle(req) {
  const h = decode(decode(req)[1] || Buffer.alloc(0));
  const r = decode(req);
  const command = h[2] || 0, sid = h[4] ? h[4].toString() : '', body = r[2] ? JSON.parse(r[2].toString()) : {};
  seen.push({ command, version: h[3], sid, body });
  if (command === 13) return response(13, 3, '{"is_host_ready":true}');
  if (command === 70) {
    registrations++;
    assert.deepStrictEqual(body, { company_name: 'SonicFlow', application_name: 'SonicFlow' });
    return response(70, 3, JSON.stringify({ session_id: sessionId }));
  }
  if (sid !== sessionId) return response(command, 4, '', err('SDK_SessionIdParseError', 'Request refused. Use the RegisterConnection command first.'));
  if (!open) return response(command, 4, '', err(106, 'No session'));
  switch (command) {
    case 42: return openName ? response(42, 3, JSON.stringify({ session_name: openName })) : response(42, 4, '', err(106, 'No session'));
    case 1: {
      const name = path.basename(body.session_path, '.ptx');
      queueLog.push('open ' + name);
      if (openName) return response(1, 4, '', err('PT_Forbidden', 'a session is open'));
      if (trouble[name] === 'wontOpen') return response(1, 4, '', err('PT_UnknownError', 'Damaged file'));
      if (trouble[name] === 'dialog') return response(1, 7, '');
      openName = trouble[name] === 'wrongOne' ? 'Something else' : name;
      return response(1, 3, '');
    }
    case 17: queueLog.push(`close ${openName} ${body.save_on_close ? 'saving' : 'without saving'}`); openName = null; return response(17, 3, '');
    case 28: {
      queueLog.push(`bounce ${body.file_name}`); exported = body;
      if (trouble[body.file_name] === 'fails') return response(28, 4, '', err('PT_InvalidParameter', 'No such bus'));
      if (trouble[body.file_name] !== 'noFile') fs.writeFileSync(path.join(body.location_info.directory, body.file_name + '.wav'), 'RIFF');
      return response(28, 3, '');
    }
    case 3:
      if (refuseLists) return response(3, 4, '', err('PT_UnknownError', 'no list'));
      if (late && --late.reads <= 0) { late.apply(); late = null; }
      return response(3, 3, JSON.stringify({ track_list: tracks, pagination_response: { total: 3 } }));
    case 73: {
      const missing = body.track_names.find((n) => !tracks.some((t) => t.name === n));
      if (missing) return response(73, 4, '', err('PT_NoTrackFound', `No track ${missing}`));
      for (const t of tracks) {
        const named = body.track_names.includes(t.name);
        if (body.selection_mode === 'SM_Replace') t.track_attributes.is_selected = named ? 'SetExplicitly' : 'None';
        if (body.selection_mode === 'SM_Add' && named) t.track_attributes.is_selected = 'SetExplicitly';
      }
      return response(73, 3, '');
    }
    case 85: case 86: {
      const key = command === 85 ? 'is_muted' : 'is_soloed';
      const apply = () => { for (const t of tracks) if (body.track_names.includes(t.name)) t.track_attributes[key] = body.enabled ? 'SetExplicitly' : 'None'; };
      if (setting === 'late') late = { reads: 3, apply };
      else if (setting !== 'never') apply();
      if (setting === 'unlisted') refuseLists = true;
      return response(command, 3, '');
    }
    case 43: return response(43, 3, JSON.stringify({ session_path: { path: sessionPath } }));
    case 35: return response(35, 3, '{"sample_rate":"SR_48000"}');
    case 36: return response(36, 3, '{"current_setting":"Bit24","possible_settings":["Bit16","Bit24","Bit32Float"]}');
    case 38: return response(38, 3, '{"current_setting":"STCR_Fps2997Drop"}');
    case 56: return response(56, 3, JSON.stringify({ current_settings: [playback], possible_settings: ['PM_Normal', 'PM_Loop'] }));
    case 32: playback = body.playback_mode; return response(32, 3, '');
    case 8: {
      const t = tracks.find((x) => x.name === body.current_name);
      if (!t) return response(8, 4, '', err('PT_NoTrackFound', `No track ${body.current_name}`));
      t.name = body.new_name; return response(8, 3, '');
    }
    case 10: exported = body; return response(10, 3, '');
    case 147: return response(147, 4, '', err(133, ''));
    default: return response(command, 4, '', err('PT_UnknownError', 'not in the stand-in'));
  }
}

const server = http2.createServer();
server.on('stream', (stream, headers) => {
  assert.strictEqual(headers[':path'], '/ptsl.PTSL/SendGrpcRequest');
  assert.strictEqual(headers['content-type'], 'application/grpc');
  const chunks = [];
  stream.on('data', (c) => chunks.push(c));
  stream.on('end', () => {
    const buf = Buffer.concat(chunks);
    assert.strictEqual(buf[0], 0);
    const msg = buf.subarray(5, 5 + buf.readUInt32BE(1));
    const out = handle(msg);
    const framed = Buffer.alloc(5 + out.length); framed.writeUInt32BE(out.length, 1); out.copy(framed, 5);
    // A long, Huffman-coded grpc-message makes the client decode real HPACK.
    stream.respond({ ':status': 200, 'content-type': 'application/grpc' }, { waitForTrailers: true });
    stream.on('wantTrailers', () => stream.sendTrailers({ 'grpc-status': '0', 'grpc-message': 'all fine, nothing to see here' }));
    stream.end(framed);
  });
});

// Asynchronous, so the server in this process can answer while the CLI waits.
const sf = (args, env = {}) => new Promise((resolve) => {
  execFile(cli, args, { env: { ...process.env, ...env }, encoding: 'utf8', timeout: 20000 }, (e, stdout, stderr) => resolve({ ok: !e, out: stdout + stderr }));
});

server.listen(0, '127.0.0.1', async () => {
  const port = String(server.address().port);
  try {
    // The CLI: registers, then sends with the session ID and header version 5.
    let r = await sf(['ptsl', 'GetSessionName', '--port', port]);
    assert.ok(r.ok, r.out);
    assert.deepStrictEqual(JSON.parse(r.out), { session_name: 'Song 1' });
    assert.deepStrictEqual(seen.map((s) => s.command), [70, 42]);
    assert.strictEqual(seen[1].sid, 'session-1');
    assert.strictEqual(seen[1].version, 5);

    // SoundFlow-style names and camelCase keys become SDK names and snake_case; a single name becomes a list.
    r = await sf(['ptsl', 'selectTracksByName', '{"trackNames":"Lead Vox","selectionMode":"SM_Add"}', '--port', port]);
    assert.ok(r.ok, r.out);
    assert.deepStrictEqual(seen[seen.length - 1].body, { track_names: ['Lead Vox'], selection_mode: 'SM_Add' });

    // Errors say what to do.
    r = await sf(['ptsl', 'SetTrackMainOutputAssignments', '{}', '--port', port]);
    assert.ok(!r.ok && /needs Pro Tools 2025\.10 or later/.test(r.out), r.out);
    r = await sf(['ptsl', 'NoSuchThing', '--port', port]);
    assert.ok(!r.ok && /no command called NoSuchThing/.test(r.out), r.out);
    r = await sf(['ptsl', 'GetSessionName', '--port', '1']);
    assert.ok(!r.ok && /isn't answering on its scripting port/.test(r.out), r.out);

    // The steps, in one run: a restart in between makes the client register again.
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'ptsl-'));
    const file = path.join(dir, 'cmd.json');
    fs.writeFileSync(file, JSON.stringify({
      formatVersion: 1, id: 'ptsl-test', name: 'PTSL test', kind: 'macro',
      steps: [
        { action: 'ptsl.selectTracks', tracks: 'Lead Vox, Drums VCA', mode: 'Replace' },
        { action: 'ptsl.trackState', tracks: 'Drums VCA', state: 'Solo', value: 'Toggle' },
        { action: 'ptsl.trackState', tracks: 'Lead Vox, BGV 1', state: 'Mute', value: 'Toggle' },
        { action: 'ptsl.tracks', only: 'Selected', saveAs: 'picked' },
        { action: 'ptsl.send', command: 'GetSessionName', saveAs: 'name' },
        { action: 'system.log', message: '{{name.session_name}}: {{picked.length}} selected' },
      ],
    }));
    const before = registrations;
    sessionId = 'session-1';
    r = await sf(['run', file, '--json'], { SONICFLOW_PTSL_PORT: port, HOME: dir });
    assert.ok(r.ok, r.out);
    assert.strictEqual(registrations, before + 1);
    assert.strictEqual(tracks[2].track_attributes.is_soloed, 'None', 'solo toggled off');
    // Lead Vox was unmuted, so both get muted.
    assert.deepStrictEqual(tracks.map((t) => t.track_attributes.is_muted), ['SetExplicitly', 'SetExplicitly', 'None']);
    assert.deepStrictEqual(tracks.map((t) => t.track_attributes.is_selected), ['SetExplicitly', 'None', 'SetExplicitly']);

    // Pro Tools restarted: the old session ID is refused once, then SonicFlow registers again and carries on.
    sessionId = 'session-2';
    fs.writeFileSync(file, JSON.stringify({ formatVersion: 1, id: 'ptsl-test2', name: 'PTSL test 2', kind: 'macro',
      steps: [{ action: 'ptsl.trackState', tracks: 'Lead Vox', state: 'Mute', value: 'Off' }] }));
    r = await sf(['run', file], { SONICFLOW_PTSL_PORT: port, HOME: dir });
    assert.ok(r.ok, r.out);
    assert.strictEqual(tracks[0].track_attributes.is_muted, 'None');

    // The starter pack's Unsolo all: Get tracks, then For each soloed track.
    tracks[0].track_attributes.is_soloed = 'SetExplicitly'; tracks[2].track_attributes.is_soloed = 'SetExplicitly';
    // Without its Pro Tools version check, which needs a Mac with Pro Tools installed.
    const unsolo = JSON.parse(fs.readFileSync(path.join(__dirname, '../../Packs/pro-tools-starter/commands/pt-sdk-unsolo-all.json'), 'utf8'));
    delete unsolo.requires;
    fs.writeFileSync(file, JSON.stringify(unsolo));
    r = await sf(['run', file], { SONICFLOW_PTSL_PORT: port, HOME: dir });
    assert.ok(r.ok, r.out);
    assert.deepStrictEqual(tracks.map((t) => t.track_attributes.is_soloed), ['None', 'None', 'None']);

    // Batch 1: session info, the loop toggle twice, and export clips to the session's Bounced Files.
    const pack = (id) => {
      const c = JSON.parse(fs.readFileSync(path.join(__dirname, `../../Packs/pro-tools-starter/commands/${id}.json`), 'utf8'));
      delete c.requires;
      fs.writeFileSync(file, JSON.stringify(c));
    };
    fs.writeFileSync(file, JSON.stringify({ schemaVersion: 1, id: 'info', name: 'Info', version: 1, tags: [], onError: 'stop',
      steps: [{ action: 'ptsl.session', saveAs: 's' }, { action: 'system.log', message: 'INFO {{s.folder}} | {{s.summary}}' }] }));
    r = await sf(['run', file], { SONICFLOW_PTSL_PORT: port, HOME: dir });
    assert.ok(r.ok && r.out.includes('INFO /Sessions/Song 1 | 48 kHz · 24-bit · 29.97 fps drop'), r.out);
    pack('pt-sdk-loop-toggle');
    r = await sf(['run', file], { SONICFLOW_PTSL_PORT: port, HOME: dir });
    assert.ok(r.ok, r.out); assert.strictEqual(playback, 'PM_Loop');
    r = await sf(['run', file], { SONICFLOW_PTSL_PORT: port, HOME: dir });
    assert.ok(r.ok, r.out); assert.strictEqual(playback, 'PM_Normal');
    pack('pt-sdk-export-clips');
    r = await sf(['run', file, '--input', 'fileType=WAV'], { SONICFLOW_PTSL_PORT: port, HOME: dir });
    assert.ok(r.ok, r.out);
    assert.deepStrictEqual(exported, { file_path: '/Sessions/Song 1/Bounced Files', file_type: 'WAV', format: 'EF_Interleaved',
      bit_depth: 'Bit24', duplicate_names: 'AutoRenaming', enforce_avid_compatibility: false });
    // Solo a track from a list: the session's tracks go into state, the choice is answered, and that track solos.
    pack('pt-sdk-pick-solo');
    r = await sf(['run', file, '--input', 'picked=BGV 1'], { SONICFLOW_PTSL_PORT: port, HOME: dir });
    assert.ok(r.ok, r.out);
    assert.deepStrictEqual(tracks.map((t) => t.track_attributes.is_soloed), ['None', 'SetExplicitly', 'None']);

    // Setup's first command (Engine/ProToolsFirstRun.swift): solo one track, run again to undo it, and leave other
    // solos alone. A name with a comma is one track.
    tracks[0].name = 'Vox, lead';
    fs.writeFileSync(file, JSON.stringify({ schemaVersion: 1, id: 'first', name: 'Solo Vox, lead', version: 1, tags: [], onError: 'stop',
      steps: [{ action: 'ptsl.trackState', tracks: 'Vox, lead', state: 'Solo', value: 'Toggle' }] }));
    r = await sf(['run', file], { SONICFLOW_PTSL_PORT: port, HOME: dir });
    assert.ok(r.ok, r.out);
    assert.deepStrictEqual(tracks.map((t) => t.track_attributes.is_soloed), ['SetExplicitly', 'SetExplicitly', 'None']);
    r = await sf(['run', file], { SONICFLOW_PTSL_PORT: port, HOME: dir });
    assert.ok(r.ok, r.out);
    assert.deepStrictEqual(tracks.map((t) => t.track_attributes.is_soloed), ['None', 'SetExplicitly', 'None']);

    // Set track state reads the change back: late is fine, never fails and names the track, unreadable is only logged.
    const mute = (value) => fs.writeFileSync(file, JSON.stringify({ schemaVersion: 1, id: 'check', name: 'Check', version: 1, tags: [], onError: 'stop',
      steps: [{ action: 'ptsl.trackState', tracks: 'Drums VCA', state: 'Mute', value }] }));
    setting = 'late'; mute('On');
    r = await sf(['run', file], { SONICFLOW_PTSL_PORT: port, HOME: dir });
    assert.ok(r.ok, r.out); assert.strictEqual(tracks[2].track_attributes.is_muted, 'SetExplicitly');
    setting = 'never'; mute('Off');
    r = await sf(['run', file], { SONICFLOW_PTSL_PORT: port, HOME: dir });
    assert.ok(!r.ok && /Mute is still on for Drums VCA/.test(r.out), r.out);
    setting = 'unlisted';
    r = await sf(['run', file], { SONICFLOW_PTSL_PORT: port, HOME: dir });
    assert.ok(r.ok && /Couldn't check the change/.test(r.out), r.out);
    assert.strictEqual(tracks[2].track_attributes.is_muted, 'None');
    setting = 'now'; refuseLists = false;

    // The bounce queue, over a folder of songs with backups and older versions.
    const album = path.join(dir, 'Album');
    const song = (folder, name, age) => {
      fs.mkdirSync(path.join(album, folder, 'Session File Backups'), { recursive: true });
      const f = path.join(album, folder, name + '.ptx');
      fs.writeFileSync(f, 'x'); fs.utimesSync(f, new Date(1e12 - age * 1e6), new Date(1e12 - age * 1e6));
      fs.writeFileSync(path.join(album, folder, 'Session File Backups', name + '.bak.001.ptx'), 'x');
    };
    song('A', 'A v1', 2); song('A', 'A v2', 1); song('B', 'B', 1); song('C', 'C', 1); song('D', 'D', 1);
    const env = { SONICFLOW_PTSL_PORT: port, SONICFLOW_PTSL_SETTLE_MS: '400', HOME: dir };
    const queue = (inputs, extra = []) => {
      pack('pt-bounce-queue'); queueLog = [];
      const all = { sessions: album, which: 'Newest in each folder', skipLabel: 'None', outputs: 'Out 1-2', buses: '', fileType: 'WAV', offline: 'True', confirm: 'yes', ...inputs };
      return sf(['run', file, ...Object.entries(all).flatMap(([k, v]) => ['--input', `${k}=${v}`]), ...extra], env);
    };
    // A dry run and a No change nothing, and both show the plan.
    r = await queue({}, ['--dry-run']);
    assert.ok(r.ok && /4 sessions, 4 bounces/.test(r.out) && /1 older session file left out/.test(r.out), r.out);
    assert.deepStrictEqual(queueLog, []);
    r = await queue({ confirm: 'no' });
    assert.ok(/Song 1 is open\. It's saved and closed first/.test(r.out), r.out);
    assert.deepStrictEqual(queueLog, []);
    // All goes well: the open session is saved, the others aren't.
    r = await queue({});
    assert.ok(r.ok, r.out);
    assert.deepStrictEqual(queueLog, ['close Song 1 saving',
      ...['A v2', 'B', 'C', 'D'].flatMap((n) => [`open ${n}`, `bounce ${n} Mix`, `close ${n} without saving`])]);
    assert.strictEqual(exported.audio_info.sample_rate, 'SR_48000');
    assert.strictEqual(exported.location_info.directory, path.join(album, 'D', 'Bounced Files'));
    assert.ok(fs.existsSync(path.join(album, 'A', 'Bounced Files', 'A v2 Mix.wav')));
    // A second time: new names. One bus fails, one session won't open, one file never appears; the rest still print.
    trouble = { 'A v2 Drums': 'fails', B: 'wontOpen', 'C Out 1-2': 'noFile' };
    r = await queue({ buses: 'Drums' });
    assert.ok(!r.ok, r.out);
    assert.ok(/Printed 4 of 8/.test(r.out), r.out);
    for (const line of [/Failed: A v2 Drums\. .*No such bus/, /Failed: B Drums\. B didn't open/, /Failed: C Out 1-2\. .*the file isn't in/, /Printed: D Drums/]) assert.ok(line.test(r.out), line + r.out);
    assert.strictEqual(queueLog.filter((l) => l.startsWith('open')).length, 4);
    assert.strictEqual(openName, null);
    trouble = {}; r = await queue({ sessions: path.join(album, 'D', 'D.ptx') });
    assert.ok(r.ok && fs.existsSync(path.join(album, 'D', 'Bounced Files', 'D Mix 2.wav')), 'nothing is replaced: ' + r.out);
    // A dialog that waits for a person, or another session than the one asked for, stops the queue.
    trouble = { B: 'dialog' };
    r = await queue({});
    assert.ok(!r.ok && /Printed 1 of 4/.test(r.out) && /Not started: D Mix/.test(r.out), r.out);
    assert.ok(!queueLog.includes('open C'));
    trouble = { B: 'wrongOne' };
    r = await queue({});
    assert.ok(!r.ok && /Something else instead of B/.test(r.out), r.out);
    assert.ok(!queueLog.some((l) => l.startsWith('bounce B')), 'nothing is bounced from the wrong session');

    // Links aren't followed, the whole disk is refused, and an unknown label is refused.
    trouble = {}; openName = null;
    fs.mkdirSync(path.join(dir, 'Other')); fs.writeFileSync(path.join(dir, 'Other', 'Other.ptx'), 'x');
    fs.symlinkSync(path.join(dir, 'Other'), path.join(album, 'Linked'));
    r = await queue({}, ['--dry-run']);
    assert.ok(r.ok && /4 sessions/.test(r.out) && !/Other/.test(r.out) && !/label/.test(r.out), r.out);
    r = await queue({ sessions: path.join(album, 'Linked') }, ['--dry-run']);
    assert.ok(!r.ok && /Linked is a link/.test(r.out), r.out);
    r = await queue({ sessions: '/' }, ['--dry-run']);
    assert.ok(!r.ok && /not the whole disk/.test(r.out), r.out);
    r = await queue({ skipLabel: 'Teal' }, ['--dry-run']);
    assert.ok(!r.ok && /Choose a Finder label/.test(r.out), r.out);
    // Plan next session, one session to a folder. It opens nothing.
    const set = path.join(dir, 'Set');
    for (const n of ['One', 'Three', 'Two']) { fs.mkdirSync(path.join(set, n), { recursive: true }); fs.writeFileSync(path.join(set, n, n + '.ptx'), 'x'); }
    const upNext = async (more = {}) => {
      fs.writeFileSync(file, JSON.stringify({ schemaVersion: 1, id: 'next', name: 'Next', version: 1, tags: [], onError: 'stop',
        steps: [{ action: 'ptsl.nextSession', ...more, saveAs: 'n' }, { action: 'system.log', message: 'NEXT {{n.name}} | {{n.folder}}' }] }));
      queueLog = [];
      return sf(['run', file, '--json'], env);
    };
    sessionPath = path.join(set, 'One', 'One.ptx');
    r = await upNext();
    assert.ok(r.ok && r.out.includes(`NEXT Three | `) && queueLog.length === 0, r.out);
    // Finder labels, set the way Finder keeps them: byte 9 of its info holds the number, doubled. 2 is green.
    if (process.platform === 'darwin') {
      const green = (f) => execFileSync('xattr', ['-wx', 'com.apple.FinderInfo', '0'.repeat(18) + '04' + '0'.repeat(44), f]);
      green(path.join(album, 'B')); green(path.join(album, 'C')); green(path.join(set, 'Three'));
      r = await queue({ skipLabel: 'Green' }, ['--dry-run']);
      assert.ok(r.ok && /2 sessions/.test(r.out) && /2 folders with a green label skipped/.test(r.out), r.out);
      r = await queue({ skipLabel: 'Red' }, ['--dry-run']);
      assert.ok(r.ok && /4 sessions/.test(r.out) && !/label skipped/.test(r.out), r.out);
      r = await upNext({ skipLabel: 'Green' });
      assert.ok(r.ok && r.out.includes('NEXT Two | '), r.out);
    }

    // No open session.
    open = false;
    r = await sf(['ptsl', 'GetTrackList', '--port', port]);
    assert.ok(!r.ok && /Open a session in Pro Tools first/.test(r.out), r.out);
    console.log('PTSL client test passed');
  } catch (e) {
    console.error(e); process.exitCode = 1;
  } finally { server.close(); }
});
