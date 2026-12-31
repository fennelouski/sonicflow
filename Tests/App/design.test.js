// The look's rules, read from the source of the Mac app and the iPhone and iPad app. Fails when something new steps
// outside them:
//   node Tests/App/design.test.js
// - Corners come from the palette's four sizes (App/Design/Design.swift, Companion/Sources/Model/Look.swift).
// - Movement uses the three shared animations: .press, .move and .fade (App/Design/Motion.swift).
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

assert.strictEqual(problems.length, 0, `\n${problems.join('\n')}`);
console.log(`design: ${files.length} files keep to the shared corners, movement and names`);
