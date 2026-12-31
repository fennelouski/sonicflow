// The look's rules, read from the source of the Mac app and the iPhone and iPad app. Fails when something new steps
// outside them:
//   node Tests/App/design.test.js
// - Corners come from the palette's four sizes (App/Design/Design.swift, Companion/Sources/Model/Look.swift).
// - Movement uses the three shared animations: .press, .move and .fade (App/Design/Motion.swift).
// - The phone page (Surfaces) keeps to the same corners, colors and icons, and screen readers aren't read the whole page.
// - A button that's only a picture has a name for VoiceOver and Voice Control.
const fs = require('fs');
const path = require('path');
const assert = require('assert');

const root = path.join(__dirname, '..', '..');
const files = ['App', 'Companion/Sources'].flatMap((dir) => fs.readdirSync(path.join(root, dir), { recursive: true })
  .filter((f) => f.endsWith('.swift')).map((f) => path.join(dir, f))).sort();
/** Where the shared values themselves are, and timing that follows data or draws its own frames. */
const motionHome = new Set(['App/Design/Motion.swift', 'Companion/Sources/Model/Look.swift']);
const problems = [];

for (const file of files) {
  const lines = fs.readFileSync(path.join(root, file), 'utf8').split('\n');
  lines.forEach((full, i) => {
    const line = full.replace(/\/\/.*$/, '');
    const say = (what) => problems.push(`${file}:${i + 1} ${what}\n    ${full.trim().slice(0, 140)}`);

    const corner = line.match(/(?:cornerRadius|topLeadingRadius|topTrailingRadius): (\d+(?:\.\d+)?)/);
    // One or two points only take the edge off something tiny, such as a resize handle.
    if (corner && Number(corner[1]) > 2) say('uses a corner size of its own');

    if (!motionHome.has(file)) {
      if (/\.(easeIn|easeOut|easeInOut|linear|spring|snappy|bouncy|smooth|interpolatingSpring)\(/.test(line) || /\.animation\(\.(snappy|bouncy|smooth|default|linear|easeIn|easeOut|easeInOut)\b/.test(line)) say('uses timing of its own');
      if (/withAnimation \{|withAnimation\(\)/.test(line)) say('uses the system\'s timing');
    }

    if (/(label: \{|\bButton\b.*\{) *Image\(systemName: [^{}]*\}/.test(line)) {
      // The name may follow on the next lines of the same chain, or be the last of a row that shares one style.
      const chain = [line];
      for (let n = i + 1; n < lines.length && /^\s*[.}]/.test(lines[n]) && n < i + 7; n++) chain.push(lines[n]);
      if (!chain.join('\n').includes('.accessibilityLabel(')) say('is a picture without a name for VoiceOver');
    }
  });
}

// The phone page: corners by size or round, movement by the shared spring or an even ease.
const read = (f) => fs.readFileSync(path.join(root, f), 'utf8');
read('Surfaces/public/styles.css').split('\n').forEach((line, i) => {
  const say = (what) => problems.push(`Surfaces/public/styles.css:${i + 1} ${what}\n    ${line.trim().slice(0, 140)}`);
  for (const [, value] of line.matchAll(/border-radius: ([^;}]+)/g)) {
    if (!/^(var\(--(radius|corner-[scb])\)|50%|99px|28%|inherit|0 99px 99px 0)$/.test(value.trim())) say('uses a corner size of its own');
  }
  if (/(transition|animation(-timing-function)?): [^;}]*(\bease\b(?!-in-out)|ease-in\b(?!-out)|ease-out\b)/.test(line)) say('uses timing of its own');
});
const page = read('Surfaces/src/app.ts'), shell = read('Surfaces/public/index.html');
if (/id="app"[^>]*aria-live/.test(shell)) problems.push('Surfaces/public/index.html reads the whole page aloud at each redraw');
if (/user-scalable=no|maximum-scale/.test(shell)) problems.push('Surfaces/public/index.html stops people from zooming in');

// On a designed surface a fixed size wouldn't follow the text size chosen in Settings; .sized does.
for (const f of ['SurfaceScreen', 'SearchAndSettings']) if (/\.font\(\.system\(size:/.test(read(`Companion/Sources/Screens/${f}.swift`))) problems.push(`${f}.swift has text of a fixed size: use .sized`);
// Keys gone gray, out of reach of the Mac, can still be read: 4.5 to 1 on a plain key and on an amber one.
const rgb = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
const light = (c) => c.map((v) => v / 255).map((v) => v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4).reduce((sum, v, i) => sum + v * [0.2126, 0.7152, 0.0722][i], 0);
for (const [where, found] of [['Companion', /away \? ([\d.]+) : 1\)\.opacity\(away \? ([\d.]+)/.exec(read('Companion/Sources/Screens/Parts.swift'))], ['The phone page', /^\.away .*opacity: ([\d.]+); filter: saturate\(([\d.]+)/m.exec(read('Surfaces/public/styles.css'))]]) {
  const [s, o] = [Number(found?.[1]), Number(found?.[2])].sort((x, y) => x - y); // the opacity is the larger
  const gray = (c) => { const l = c[0] * 0.2126 + c[1] * 0.7152 + c[2] * 0.0722; return c.map((v) => l + (v - l) * s); };
  const over = (hex) => gray(rgb(hex)).map((v, i) => v * o + rgb('#18212A')[i] * (1 - o));
  for (const [text, key] of [['#EDF2F5', '#222E39'], ['#A4B1BC', '#222E39'], ['#141517', '#F2A93B']]) {
    const [a, b] = [light(over(text)), light(over(key))].sort((x, y) => y - x), ratio = (a + 0.05) / (b + 0.05);
    if (!(ratio >= 4.5)) problems.push(`${where}: ${text} on ${key} has too little contrast offline, ${ratio.toFixed(1)}`);
  }
}

// One set of icons and tile colors everywhere: the copies are the same as the originals.
const hues = Object.fromEntries([...read('Engine/SymbolHue.swift').matchAll(/case \.(\w+): return "(#\w{6})"/g)].reduce((m, [, name, hex]) => m.set(name, [...(m.get(name) ?? []), hex]), new Map()));
for (const [where, found] of [['Surfaces/src/app.ts', page.matchAll(/(\w+): \['(#\w{6})', '(#\w{6})'\]/g)],
  ['Companion/Sources/Screens/Parts.swift', read('Companion/Sources/Screens/Parts.swift').matchAll(/case \.(\w+): \("(#\w{6})", "(#\w{6})"\)/g)]]) {
  const all = [...found];
  assert.ok(all.length >= 7, `${where} has its tile colors`);
  for (const [, name, top, bottom] of all) if (hues[name]?.join() !== [top, bottom].join()) problems.push(`${where} has its own ${name}: ${top}, ${bottom}`);
}
const same = (file, name) => fs.existsSync(path.join(root, file)) && fs.readFileSync(path.join(root, file)).equals(fs.readFileSync(path.join(root, 'third_party/art', `${name}.png`)));
for (const name of read('Companion/Sources/Screens/Parts.swift').match(/enum Art: [^{]+\{\s*case ([^\n]+)/)[1].split(', ')) {
  if (!same(`Companion/Sources/Assets.xcassets/Art/${name}.imageset/${name}.png`, name)) problems.push(`Companion's ${name} icon is missing or differs from third_party/art`);
}
for (const name of page.match(/const ART = \[([^\]]+)\]/)[1].replace(/['\s]/g, '').split(',')) {
  if (!read('Surfaces/package.json').includes(`${name}.png`) || !read('Surfaces/public/sw.js').includes(`'${name}'`)) problems.push(`Surfaces leaves out the ${name} icon`);
}

assert.strictEqual(problems.length, 0, `\n${problems.join('\n')}`);
console.log(`design: ${files.length} files and the phone page keep to the shared corners, movement and names`);
