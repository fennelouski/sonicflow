// Every action in the Mac app answers the person who did it (see App/Design/Reply.swift). This reads the app's source and
// fails when something new would be silent:
//   node Tests/App/replies.test.js
const fs = require('fs');
const path = require('path');
const assert = require('assert');

const app = path.join(__dirname, '..', '..', 'App');
const files = fs.readdirSync(app, { recursive: true }).filter((f) => f.endsWith('.swift')).sort();

/** The source with comments and the insides of strings blanked, so braces and words in them don't count. Same length. */
function code(source) {
  let out = '';
  let i = 0;
  const blank = (n) => { for (; n > 0 && i < source.length; n--, i++) out += source[i] === '\n' ? '\n' : ' '; };
  const string = () => {
    const quote = source.startsWith('"""', i) ? '"""' : '"';
    out += '"'; i++; blank(quote.length - 1);
    while (i < source.length && !source.startsWith(quote, i)) {
      if (source.startsWith('\\(', i)) {
        // Code inside a string: keep only its nesting.
        blank(2);
        for (let depth = 1; depth > 0 && i < source.length;) {
          if (source[i] === '"') { string(); continue; }
          if (source[i] === '(') depth++;
          if (source[i] === ')') depth--;
          blank(1);
        }
      } else blank(source[i] === '\\' ? 2 : 1);
    }
    blank(quote.length - 1); out += '"'; i++;
  };
  while (i < source.length) {
    if (source.startsWith('//', i)) blank(source.indexOf('\n', i) < 0 ? source.length - i : source.indexOf('\n', i) - i);
    else if (source.startsWith('/*', i)) blank(source.indexOf('*/', i) + 2 - i);
    else if (source[i] === '"') string();
    else out += source[i++];
  }
  return out;
}

const pairs = { '(': ')', '{': '}', '[': ']' };
/** The index just past the bracket that closes the one at `i`. */
function close(text, i) {
  for (let depth = 0; i < text.length; i++) {
    if (pairs[text[i]]) depth++;
    else if (Object.values(pairs).includes(text[i]) && --depth === 0) return i + 1;
  }
  return i;
}

/** The end of a view expression that starts at `i`: its arguments, closures and every modifier after it. */
function expressionEnd(text, i) {
  i += /^\w*/.exec(text.slice(i))[0].length;
  for (;;) {
    const next = /^\s*(?:(\w+:\s*)?\{|\()/.exec(text.slice(i));
    if (next) { i = close(text, i + next[0].length - 1); continue; }
    const modifier = /^\s*\.\w+/.exec(text.slice(i));
    if (!modifier) return i;
    i += modifier[0].length;
  }
}

/** What opens each brace around `at`, innermost first: the text before it on its line, and where it is. */
function around(text, at) {
  const open = [];
  for (let i = 0; i < at; i++) { if (text[i] === '{') open.push(i); else if (text[i] === '}') open.pop(); }
  return open.reverse().map((i) => ({ at: i, head: text.slice(text.lastIndexOf('\n', i) + 1, i) }));
}

const problems = [];
for (const file of files) {
  const source = fs.readFileSync(path.join(app, file), 'utf8');
  const text = code(source);
  const lineOf = (i) => source.slice(0, i).split('\n').length;
  const say = (i, why) => problems.push(`App/${file}:${lineOf(i)}: ${why}`);
  const each = (pattern, check) => { for (const m of text.matchAll(pattern)) check(m.index, m); };
  const lineText = (i) => source.slice(source.lastIndexOf('\n', i) + 1, source.indexOf('\n', i));

  // 1. The press.
  each(/\.buttonStyle\(\.(plain|borderless|bordered\w*|link|automatic)\)/g, (i, m) => say(i, `.${m[1]} buttons don't show a press: use .pbPlain`));
  each(/\.onTapGesture\b/g, (i) => {
    if (file !== 'Design/Reply.swift' && !lineText(i).includes('// Quiet:')) say(i, 'use .onPress, which shows the click, or say why not in a "// Quiet:" comment');
  });
  each(/: ButtonStyle \{/g, (i) => {
    if (!text.slice(i, close(text, i + 14)).includes('.answersPress(')) say(i, 'a button style has to end with .answersPress');
  });
  each(/\bButton\s*[({]/g, (i) => {
    if (text.slice(i, expressionEnd(text, i)).includes('.buttonStyle(')) return;
    // Menus flash the item that's picked, and a style set around several buttons counts for each.
    const inMenu = /\bMenu\b[^{]*$|\.contextMenu\b|CommandGroup|CommandMenu/;
    const styled = around(text, i).some(({ at, head }) => inMenu.test(head) || /\.buttonStyle\(/.test(text.slice(close(text, at), expressionEnd(text, close(text, at)))));
    if (styled || /MenuItem|\bbutton\b|Button: View/.test(around(text, i).map((b) => b.head).join('\n') + lineText(i).split('Button')[0])) return;
    // Hidden ones only carry a keyboard shortcut, whose result shows.
    if (text.slice(i, expressionEnd(text, i)).includes('.opacity(0)')) return;
    say(i, 'a button without a style of the app\'s own: add .buttonStyle(.pb) or another in Design');
  });

  // 2. The result.
  each(/NSPasteboard\.general\.setString|\.clearContents\(\)/g, (i) => {
    if (file !== 'Design/Reply.swift') say(i, 'copy with model.copy, which says so');
  });
  each(/\.request\(\)/g, (i) => {
    if (!['Design/Reply.swift', 'Feedback/FeedbackDraft.swift'].includes(file) && /[pP]erm/.test(lineText(i))) say(i, 'ask with model.ask(for:), which says so');
  });
  const changes = /\b(?:library\.(?:save(?!Teams)\w*|delete\w*|setPinned|promote|approve|restore|addIcon)|themes\.(?:export|importTheme)|PackIO\.install|Teams\.save|ConflictDetector\.resolve)\(/g;
  each(changes, (i) => {
    if (file === 'ScreenTour.swift') return;
    // Somewhere in the function or closure that makes the change, it says that it did. One that throws leaves that to its caller.
    const scopes = around(text, i);
    const scope = scopes.find(({ head }) => /\bfunc\b/.test(head)) ?? scopes.find(({ head }) => /\bButton\b/.test(head)) ?? scopes[0];
    if (/\bthrows\b/.test(scope?.head ?? '')) return;
    const body = scope ? text.slice(scope.at, close(text, scope.at)) : '';
    if (!/\bdid\(|\bsay\w*\(|\bcopy\(/.test(body)) say(i, 'changes something without saying so: call model.did');
  });
}

assert.deepStrictEqual(problems, [], `\n${problems.join('\n')}\n`);
console.log(`replies: ${files.length} files, every press, copy and save answers`);
