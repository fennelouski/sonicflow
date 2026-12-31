// Builds the website and checks it: no unfilled placeholders, every internal link and anchor resolves,
// the Markdown renderer escapes HTML, and release-time settings switch the download and GitHub links.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm'), { execFileSync } = require('child_process');
const root = path.resolve(__dirname, '../..');
const cfgPath = path.join(root, 'Site/site.json');
const original = fs.readFileSync(cfgPath, 'utf8');

function build(overrides) {
  fs.writeFileSync(cfgPath, JSON.stringify(Object.assign(JSON.parse(original), overrides), null, 2));
  execFileSync(process.execPath, [path.join(root, 'scripts/build-site.mjs')], { stdio: 'pipe' });
  const out = path.join(root, 'Site/dist');
  const pages = {};
  const walk = (d) => fs.readdirSync(d, { withFileTypes: true }).forEach((e) => {
    const p = path.join(d, e.name);
    if (e.isDirectory()) walk(p); else if (p.endsWith('.html')) pages[path.relative(out, p)] = fs.readFileSync(p, 'utf8');
  });
  walk(out);
  return { out, pages };
}

function checkLinks({ out, pages }) {
  for (const [rel, html] of Object.entries(pages)) {
    assert(!/\{\{[A-Z_]+\}\}/.test(html), `${rel} has an unfilled placeholder`);
    assert(!html.includes('[APP NAME]') && !html.includes('[VERSION]'), `${rel} has a design placeholder`);
    for (const [, href] of html.matchAll(/href="([^"]+)"/g)) {
      if (/^(https?:|mailto:)/.test(href)) continue;
      const [file, anchor] = href.split('#');
      const target = file ? path.normalize(path.join(path.dirname(rel), file)) : rel;
      assert(file === '' || fs.existsSync(path.join(out, target)), `${rel} links to missing ${href}`);
      if (anchor && target.endsWith('.html')) {
        assert(new RegExp(`id="${anchor}"`).test(pages[target] || ''), `${rel} links to missing anchor ${href}`);
      }
    }
  }
}

/** The app's design rules (Tests/App/design.test.js), for the website: one family of corners, springs for what moves and
    an ease for what fades, marks with a shape, and a name for everything a screen reader reaches. */
function design({ pages }) {
  const css = ['styles', 'home', 'install'].map((f) => fs.readFileSync(path.join(root, `Site/${f}.css`), 'utf8')).join('\n');
  for (const [, r] of css.matchAll(/border-radius:([^;}]+)/g)) assert(/^(?:(?:var\(--(?:corner(?:-[scb])?|tile|pill)\)|50%|inherit|0) ?)+$/.test(r), `corner outside the family: ${r}`);
  for (const [, t] of css.matchAll(/[{;]transition:([^;}]+)/g)) for (const part of t.split(/,(?![^(]*\))/)) {
    if (/transition-|content-visibility|^none/.test(part)) continue;
    assert(/ease-in-out|var\(--(?:spring|ease)\)/.test(part), `no easing: ${part}`);
    if (/^(?:transform|left)\b/.test(part)) assert(part.includes('var(--spring)'), `moves without a spring: ${part}`);
  }
  assert(css.includes('prefers-reduced-motion:reduce') && css.includes(':focus-visible'), 'Reduce Motion and keyboard focus');
  for (const [rel, html] of Object.entries(pages)) {
    assert(html.includes('site.js'), `${rel} answers a press`);
    assert(!/style="[^"]*border(?:-left|-radius)?:/.test(html), `${rel} draws its own border or corner`);
    for (const [img] of html.matchAll(/<img [^>]*>/g)) assert(/ alt="/.test(img), `${rel}: a picture without alt text: ${img}`);
    for (const [, inner] of html.matchAll(/<(?:button|summary)[^>]*>([\s\S]*?)<\/(?:button|summary)>/g)) assert(inner.replace(/<[^>]+>/g, '').trim(), `${rel}: a control without a name`);
    const names = [...html.matchAll(/<(?:button|summary)[^>]*>([\s\S]*?)<\/(?:button|summary)>/g)].map((m) => m[1].replace(/<[^>]+>/g, '').trim());
    assert.strictEqual(new Set(names).size, names.length, `${rel}: two controls share a name`);
  }
}

try {
  // Before release: no repository, download or license yet.
  let site = build({ projectURL: '', downloadURL: '', license: '' });
  checkLinks(site);
  const index = site.pages['index.html'];
  assert(index.includes('Not released yet · will need macOS 14 or later') && !index.includes('Version 0.1.0'), 'no version number before release');
  assert(!index.includes('View on GitHub'), 'no GitHub button without a repository');
  // Pre-release: the page says so, points at progress, and makes no open-source or download claim.
  assert((index.includes('See what&#39;s built') || index.includes("See what's built")) && index.includes('href="changelog.html"'), 'progress link before release');
  // SonicFlow is free for everyone, forever: the page says so and never offers a paid tier.
  assert(site.pages['faq.html'].includes('Yes, for everyone, forever') && index.includes('Free forever, no tiers'), 'free forever is stated');
  assert(index.includes('Pre-release.') && index.includes('Not released yet') && !index.includes('Download for Mac'), 'pre-release wording');
  assert(!index.includes('open source under'), 'no open-source claim without a repository');
  assert(!site.pages['install.html'] && !index.includes('install.html'), 'nothing to install before the source is public');
  assert(site.pages['packs.html'].includes('<title>Packs ·'), 'packs page title');
  assert(/<summary>\d+ commands</.test(site.pages['packs.html']) && site.pages['packs.html'].includes('<strong>Open insert 1</strong>'), 'packs page lists every command, scripts included');
  // The script check carries the app's import rules and gives the same answers.
  {
    const html = site.pages['check.html'];
    const js = /<script>\n([\s\S]*?)<\/script>/.exec(html)[1].split('const esc =')[0];
    const sandbox = {}; vm.createContext(sandbox); vm.runInContext(js + ';this.RULES = RULES; this.checkScript = checkScript;', sandbox);
    const lines = sandbox.checkScript(sandbox.RULES, 'sf.ui.proTools.appActivateMainWindow();\nsf.ui.proTools.colorsSelect(); // .trackOpenPlugin()\nsf.ui.proTools.waitForNoModals();\nsf.soundflow.runCommand({ commandId: "x" });\nsf.ui.proTools.trackDeselectAll();\nsf.ui.proTools.trackMakeCoffee();');
    assert.strictEqual(JSON.stringify(lines.map((l) => l.line)), '[2,4,6]', JSON.stringify(lines));
    assert(lines[0].note.startsWith('colorsSelect: ') && lines[2].note.startsWith('sf.ui.proTools.trackMakeCoffee isn\'t supported'));
    assert(html.includes('nothing you paste is sent anywhere'), 'script check says it stays in the page');
    assert(site.pages['index.html'].includes('href="check.html"'), 'home page links the script check');
  }
  assert(site.pages['packs.html'].includes('These will ship with') && !site.pages['packs.html'].includes('in the repository'), 'packs page before release');
  assert(!index.includes('Apple silicon and Intel'), 'no architecture claim until the build is universal');
  assert(site.pages['switching.html'].includes('To be published at release'), 'source row before release');
  assert(/<meta name="description" content="Keyboard shortcuts for/.test(site.pages['docs/shortcuts.html']), 'doc descriptions are prose');
  assert(site.pages['docs/index.html'] && !/<p class="s">\|/.test(site.pages['docs/index.html']), 'doc summaries are prose, not tables');
  assert(site.pages['index.html'].includes('the license is being chosen'), 'license wording without a license');
  // A chosen license before the repository is public: named, and the source still to come.
  const licensed = build({ projectURL: '', downloadURL: '', license: 'GPL-3.0' });
  assert(licensed.pages['index.html'].includes('free, under the GPL-3.0 license. Its source will be published'), 'license wording before the repository');
  assert(!licensed.pages['index.html'].includes('open source under'), 'not called open source before the source is out');
  for (const [rel, html] of Object.entries(site.pages)) assert(!/open source/i.test(html), `${rel} claims open source before release`);
  for (const name of ['user-guide', 'script-api', 'actions', 'building']) assert(site.pages[`docs/${name}.html`], `docs/${name}.html built`);
  // sonicflow.nathanfennel.com/docs serves the docs index without a trailing slash, so its links can't be bare names.
  assert(!/href="(?!\.\.\/|https?:|#)[^"]+"/.test(site.pages['docs/index.html']), 'docs index links work from /docs and /docs/index.html');
  for (const daw of ['pro-tools', 'logic', 'live']) {
    assert(site.pages[`docs/getting-started-${daw}.html`], `getting started with ${daw} built`);
    assert(site.pages['faq.html'].includes(`href="docs/getting-started-${daw}.html"`), `the FAQ links getting started with ${daw}`);
  }
  assert(site.pages['packs.html'].includes('Pro Tools starter'), 'packs page lists the starter packs');
  // Each DAW card says what it's for by job and what it needs, and links its getting-started guide.
  for (const guide of ['getting-started-pro-tools', 'getting-started-logic', 'getting-started-live', 'getting-started-cubase', 'getting-started-rx']) {
    assert(site.pages['features.html'].includes(`href="docs/${guide}.html">First ten minutes`), `features page links ${guide} from a Needs line`);
  }
  assert((site.pages['features.html'].match(/<strong>Needs:<\/strong>/g) || []).length === 5, 'a Needs line for each DAW and RX');
  // With a site URL, search engines read that it's free.
  if (/<link rel="canonical"/.test(site.pages['index.html'])) {
    const ld = /<script type="application\/ld\+json">(.*?)<\/script>/.exec(site.pages['index.html']);
    assert(ld, 'structured data on the front page');
    const data = JSON.parse(ld[1]);
    assert(data['@type'] === 'SoftwareApplication' && data.offers.price === '0', 'it says the app is free');
  }
  for (const id of ['pro-tools', 'logic-pro', 'ableton-live', 'cubase', 'izotope-rx']) {
    assert(site.pages['features.html'].includes(`id="${id}"`) && site.pages['features.html'].includes(`href="#${id}"`), `pack card ${id} has an anchor`);
  }
  // The dated line says what every build checks, from the packs themselves.
  const checked = /<strong>Checked on every build<\/strong>, last on (\d{1,2} [A-Z][a-z]+ \d{4}|each build): all ([\d,]+) pack files/.exec(site.pages['features.html']);
  assert(checked, 'the checked-on-every-build line, dated');
  assert(Number(checked[2].replace(/,/g, '')) > 400, 'it counts the pack files');
  // The comparison shows the rows people decide on, with the rest one click away.
  const [shortTable, rest] = site.pages['switching.html'].split('<details class="more-compare">');
  assert(rest, 'the full comparison is in a disclosure');
  const visible = (shortTable.split('<section id="switch"')[1].match(/<th scope="row">/g) || []).length;
  assert(visible === 7, `7 comparison rows show at first, not ${visible}`);
  assert(/<th scope="row">Price<\/th>/.test(shortTable) && /<th scope="row">Runs inside Pro Tools<\/th>/.test(shortTable) && /Stay with SoundFlow if/.test(shortTable) && /<th scope="row">AI assistant<\/th>/.test(rest), 'price up top, the rest folded');
  // Before release the header's main button says Changelog, so it must go there, not to the hero.
  assert(/<a class="b p" href="changelog.html">Changelog<\/a>/.test(site.pages['index.html']), 'header Changelog button links the changelog');
  assert(site.pages['features.html'].includes('comp with Quick Swipe') && site.pages['features.html'].includes('load any device or plug-in by name'), 'Logic and Live cards list jobs');
  assert(site.pages['docs/actions.html'].includes('<code>app.launch</code>'), 'action reference rendered');
  // Everything is served from the site itself: no fonts, scripts or images from elsewhere.
  for (const [rel, html] of Object.entries(site.pages)) {
    assert(!/(src|href)="https?:\/\/(?!soundflow\.org|example\.org|sonicflow\.nathanfennel\.com)[^"]*"[^>]*>/.test(html.replace(/<a [^>]*>/g, '')), `${rel} loads something from another site`);
    assert(!html.includes('googleapis'), `${rel} uses Google Fonts`);
  }
  assert(fs.existsSync(path.join(site.out, 'fonts/ibm-plex-sans-latin-400-normal.woff2')), 'fonts copied');
  assert(fs.existsSync(path.join(site.out, 'social.png')) && fs.existsSync(path.join(site.out, 'icon.svg')), 'social card and icon copied');
  assert(site.pages['404.html'].includes('That page isn'), '404 page built');
  // Canonical links and the sitemap follow siteURL.
  assert(index.includes('<link rel="canonical" href="https://sonicflow.nathanfennel.com/">'), 'home canonical');
  assert(site.pages['docs/packs.html'].includes('href="https://sonicflow.nathanfennel.com/docs/packs.html"'), 'doc canonical');
  assert(!site.pages['404.html'].includes('rel="canonical"'), 'no canonical on the 404 page');
  const sitemap = fs.readFileSync(path.join(site.out, 'sitemap.xml'), 'utf8');
  assert(sitemap.includes('<loc>https://sonicflow.nathanfennel.com/</loc>') && sitemap.includes('/docs/user-guide.html') && !sitemap.includes('404'), 'sitemap');
  assert(fs.readFileSync(path.join(site.out, 'robots.txt'), 'utf8').includes('Sitemap: https://sonicflow.nathanfennel.com/sitemap.xml'));
  // The changelog feed: one entry per version heading, each pointing at that heading on the changelog page.
  const feed = fs.readFileSync(path.join(site.out, 'changelog.xml'), 'utf8');
  const versions = fs.readFileSync(path.join(root, 'CHANGELOG.md'), 'utf8').match(/^## /gm).length;
  assert.strictEqual((feed.match(/<entry>/g) || []).length, versions, 'a feed entry per version');
  for (const [, anchor] of feed.matchAll(/<id>https:\/\/sonicflow\.nathanfennel\.com\/changelog\.html#([^<]+)<\/id>/g)) {
    assert(site.pages['changelog.html'].includes(`id="${anchor}"`), `feed entry #${anchor} is on the changelog page`);
  }
  assert(!/<updated>(?!\d{4}-\d\d-\d\dT)/.test(feed), 'feed dates are timestamps');
  assert(index.includes('href="changelog.xml"') && index.includes('application/atom+xml'), 'the home page links the feed');
  assert(site.pages['switching.html'].includes('id="switch"') && site.pages['faq.html'].includes('id="faq"') && site.pages['features.html'].includes('id="help-test"'), 'switching, FAQ and help-test sections');
  // The scroll story: old links to sections that moved still land, every chapter has a still picture for people
  // without WebGL or who asked for less motion, and the deck it draws comes from the packs.
  for (const [, id, page] of index.match(/const moved = \{([^}]*)\}/)[1].matchAll(/'?([\w-]+)'?: '(\w+)'/g)) assert(new RegExp(`id="${id}"`).test(site.pages[`${page}.html`]), `#${id} moved to ${page}.html`);
  const chapters = [...index.matchAll(/data-ch="(\w+)"/g)].map((m) => m[1]);
  assert.deepStrictEqual(chapters, ['hero', 'apps', 'press', 'rack', 'log', 'mac', 'phone', 'night'], 'story chapters');
  for (const c of chapters) assert(index.includes(`src="story/${c}.jpg"`) && fs.existsSync(path.join(site.out, `story/${c}.jpg`)), `a still for ${c}`);
  const decks = JSON.parse(/id="decks">(.*?)<\/script>/.exec(index)[1]);
  assert(Object.values(decks).every((d) => d.length === 12) && decks.pt.some((k) => k && k.label === 'Save as next version'), 'the key the story presses is on the deck');
  assert(!index.includes('notarized by Apple'), 'no notarization claim before it happens');
  // Without a siteURL, no canonical links or sitemap.
  site = build({ siteURL: '' });
  assert(!site.pages['index.html'].includes('rel="canonical"') && !fs.existsSync(path.join(site.out, 'sitemap.xml')), 'no siteURL, no canonical');
  assert(!fs.existsSync(path.join(site.out, 'changelog.xml')) && !site.pages['index.html'].includes('changelog.xml'), 'no siteURL, no feed');

  // Source only: a repository but no download yet.
  site = build({ projectURL: 'https://example.org/sonicflow', downloadURL: '', license: 'MIT' });
  checkLinks(site);
  assert(site.pages['index.html'].includes('<a class="b p" href="install.html">Install SonicFlow</a>'), 'install link with a repository but no download');
  assert(!site.pages['index.html'].includes('Download for Mac'), 'no download button without a download');
  {
    const home = site.pages['index.html'], install = site.pages['install.html'];
    assert(home.includes('id="install"') && !home.includes('Not released yet'), 'the home page leads to installing it');
    for (const html of [home, install]) {
      assert(html.includes('Send feedback') && !/\/issues|mailto:|<form/i.test(html), 'feedback is given in the app: the site says where, and takes none itself');
    }
    assert(site.pages['privacy.html'].includes('no automatic crash reporting') && !site.pages['privacy.html'].includes('never sends'), 'the privacy page covers feedback');
    assert(install.includes('git clone https://example.org/sonicflow.git') && install.includes('href="docs/building.html"') && !install.includes('Download for Mac'), 'the install page builds from source');
    assert(site.pages['docs/index.html'].includes('href="../install.html">Install</a>'), 'the header button goes to the install page everywhere');
  }

  // At release.
  site = build({ projectURL: 'https://example.org/sonicflow', downloadURL: 'https://example.org/SonicFlow.dmg', license: 'MIT', notarized: true });
  checkLinks(site);
  assert(site.pages['index.html'].includes('View on GitHub'));
  assert(site.pages['index.html'].includes('href="https://example.org/SonicFlow.dmg"'));
  assert(site.pages['index.html'].includes('Download for Mac') );
  assert(site.pages['install.html'].includes('href="https://example.org/SonicFlow.dmg"') && !site.pages['install.html'].includes('scripts/build-app.sh &&'), 'the install page starts with the download');
  assert(site.pages['index.html'].includes('open source under the MIT license'));
  assert(site.pages['index.html'].includes('Signed and notarized by Apple'));
  assert(site.pages['index.html'].includes('Apple silicon and Intel') && !/Pre-release/.test(site.pages['index.html'] + site.pages['switching.html']), 'a release is not called a pre-release');
  assert(/<li><strong>Install it<\/strong>Download it[^\n]*<a href="install.html">/.test(site.pages['features.html']) && !site.pages['features.html'].includes('Paste one block'), 'the first ten minutes start with the download');

  // The website leaves out the repository's notes on what hasn't been tried, and keeps what was.
  import(path.join(root, 'scripts/build-site.mjs')).then(({ published }) => {
    assert.strictEqual(published('Opens the mixer. Not yet tried in Pro Tools 2026.4. Then stops.'), 'Opens the mixer. Then stops.');
    assert.strictEqual(published('From the RX 11 manual; not yet tried in RX.'), 'From the RX 11 manual.');
    assert.strictEqual(published('Tried in Logic Pro 13.0.1. If a file is not in the folder, it stops.'), 'Tried in Logic Pro 13.0.1. If a file is not in the folder, it stops.');
    for (const [rel, html] of Object.entries(site.pages)) assert(!/not yet (?:been )?(?:tried|tested|run in)|(?:haven't|hasn't) been (?:tried|tested)|nobody has|no one has/i.test(html), `${rel} lists what hasn't been tried`);
  }).catch((e) => { console.error(e); process.exitCode = 1; });

  // The renderer escapes HTML and refuses script links.
  import(path.join(root, 'scripts/build-site.mjs')).then(({ markdown }) => {
    const html = markdown('Hi <b>x</b> [a](javascript:alert(1)) `<i>`\n\n| a | b |\n|---|---|\n| <x> | y |');
    assert(!html.includes('<b>') && !html.includes('<x>') && !html.includes('javascript:'), html);
    assert(html.includes('<code>&lt;i&gt;</code>'));
    design(site);
    console.log('site tests passed');
  }).catch((e) => { console.error(e); process.exitCode = 1; });
} finally {
  fs.writeFileSync(cfgPath, original);
  execFileSync(process.execPath, [path.join(root, 'scripts/build-site.mjs')], { stdio: 'pipe' });
}
