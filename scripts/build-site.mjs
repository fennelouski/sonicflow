#!/usr/bin/env node
// Builds the website in Site/dist from Site/index.html, the docs, the changelog and the starter packs.
// No dependencies. Values that only exist at release time (repository, download, license) come from Site/site.json;
// when one is empty, the parts of the page that need it are hidden or reworded rather than linking nowhere.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';
import { ICONS } from '../Site/story/icons.js';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const site = path.join(root, 'Site');
const out = path.join(site, 'dist');
const config = JSON.parse(fs.readFileSync(path.join(site, 'site.json'), 'utf8'));
const appName = config.appName || 'SonicFlow';
const libSwift = fs.readFileSync(path.join(root, 'Engine/Library.swift'), 'utf8');
const version = (libSwift.match(/static let version = "([^"]+)"/) || [])[1] || '0.0.0';
const siteURL = (config.siteURL || '').replace(/\/$/, '');
const pages = [];

/// Canonical link, Open Graph and Twitter tags for a page at `rel` (such as "docs/packs.html").
function meta(rel, title, description) {
  if (!siteURL || !rel) return '';
  const url = `${siteURL}/${rel === 'index.html' ? '' : rel}`;
  pages.push(url);
  const d = description ? esc(description) : '';
  return `<link rel="canonical" href="${url}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="${esc(appName)}">
<meta property="og:url" content="${url}">
<meta property="og:title" content="${esc(title)}">
${d ? `<meta property="og:description" content="${d}">\n` : ''}<meta property="og:image" content="${siteURL}/social.png">
<meta name="twitter:card" content="summary_large_image">
`;
}

export const docs = [
  ['user-guide', 'User guide'], ['getting-started-pro-tools', 'Getting started with Pro Tools'], ['getting-started-logic', 'Getting started with Logic Pro'], ['getting-started-live', 'Getting started with Ableton Live'], ['getting-started-rx', 'Getting started with iZotope RX'], ['getting-started-cubase', 'Getting started with Cubase and Nuendo'], ['voice-control', 'Run commands by voice'], ['ai-agents', 'Write commands with an AI agent'], ['pro-tools-sdk', 'Pro Tools Scripting SDK (PTSL)'],
  ['known-issues', 'Requirements and known issues'], ['compatibility', 'Compatibility'], ['migration', 'Migration guide'], ['command-format', 'Command format'],
  ['script-api', 'Script API'], ['soundflow-scripts', 'SoundFlow scripts'], ['actions', 'Action reference'], ['packs', 'Making packs'],
  ['themes', 'Themes and brand kits'], ['shortcuts', 'Keyboard shortcuts'], ['building', 'Building from source'],
];

// MARK: Markdown

const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

function inline(text) {
  const codes = [];
  let s = text.replace(/`([^`]+)`/g, (_, c) => { codes.push(c); return `\u0000${codes.length - 1}\u0000`; });
  s = esc(s);
  s = s.replace(/\[([^\]]+)\]\(([^)\s]+)\)/g, (_, label, href) => {
    const h = href.replace(/^([\w-]+)\.md(#.*)?$/, '$1.html$2');
    const safe = /^(https?:|mailto:|#|[\w./-]+$)/.test(h) ? h : '#';
    return `<a href="${safe}">${label}</a>`;
  });
  s = s.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>').replace(/(^|[\s(])\*([^*\s][^*]*)\*/g, '$1<em>$2</em>');
  return s.replace(/\u0000(\d+)\u0000/g, (_, i) => `<code>${esc(codes[+i])}</code>`);
}

export function markdown(src) {
  const lines = src.replace(/\r/g, '').split('\n');
  const html = [];
  let i = 0;
  const isBlockStart = (l) => /^(#{1,6}\s|```|\|.*\|\s*$|\s*[-*]\s|\s*\d+\.\s)/.test(l);
  while (i < lines.length) {
    const line = lines[i];
    if (!line.trim()) { i++; continue; }
    if (line.startsWith('```')) {
      const code = [];
      i++;
      while (i < lines.length && !lines[i].startsWith('```')) code.push(lines[i++]);
      i++;
      html.push(`<pre><code>${esc(code.join('\n'))}</code></pre>`);
      continue;
    }
    const h = line.match(/^(#{1,6})\s+(.*)$/);
    if (h) {
      const level = h[1].length, text = h[2].trim();
      const id = text.toLowerCase().replace(/<[^>]+>|`/g, '').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
      html.push(`<h${level} id="${id}">${inline(text)}</h${level}>`);
      i++;
      continue;
    }
    if (/^\|.*\|\s*$/.test(line)) {
      const rows = [];
      while (i < lines.length && /^\|.*\|\s*$/.test(lines[i])) rows.push(lines[i++]);
      const cells = (r) => r.trim().replace(/^\||\|$/g, '').split('|').map((c) => c.trim());
      const hasHead = rows.length > 1 && /^\|[\s:|-]+\|$/.test(rows[1].trim());
      let t = '<table>';
      if (hasHead) t += '<thead><tr>' + cells(rows[0]).map((c) => `<th>${inline(c)}</th>`).join('') + '</tr></thead>';
      t += '<tbody>' + rows.slice(hasHead ? 2 : 0).map((r) => '<tr>' + cells(r).map((c) => `<td>${inline(c)}</td>`).join('') + '</tr>').join('') + '</tbody></table>';
      html.push(t);
      continue;
    }
    const list = line.match(/^\s*([-*]|\d+\.)\s/);
    if (list) {
      const ordered = /\d/.test(list[1]);
      const items = [];
      while (i < lines.length && /^\s*([-*]|\d+\.)\s/.test(lines[i])) {
        let item = lines[i++].replace(/^\s*([-*]|\d+\.)\s+/, '');
        while (i < lines.length && /^\s{2,}\S/.test(lines[i]) && !/^\s*([-*]|\d+\.)\s/.test(lines[i])) item += ' ' + lines[i++].trim();
        items.push(`<li>${inline(item)}</li>`);
      }
      html.push(ordered ? `<ol>${items.join('')}</ol>` : `<ul>${items.join('')}</ul>`);
      continue;
    }
    const para = [];
    while (i < lines.length && lines[i].trim() && !isBlockStart(lines[i])) para.push(lines[i++].trim());
    if (para.length) html.push(`<p>${inline(para.join(' '))}</p>`);
    else i++;
  }
  return html.join('\n');
}

// MARK: Pages

// Three stages: not public yet, source public but no download, released. Claims on the page follow the stage.
const stage = config.downloadURL ? 'released' : (config.projectURL ? 'source' : 'prerelease');
const openSource = Boolean(config.projectURL && config.license);
const download = {
  released: { href: config.downloadURL, label: 'Download for Mac', nav: 'Install' },
  source: { href: 'install.html', label: `Install ${esc(appName)}`, nav: 'Install' },
  prerelease: { href: 'changelog.html', label: "See what's built", nav: 'Changelog' },
}[stage];

function header(rootPrefix, current) {
  const link = (href, label, key) =>
    `<a class="navlink" href="${href}"${current === key ? ' aria-current="page"' : ''}>${label}</a>`;
  return `<header class="top"><div class="wrap">
<a href="${rootPrefix}index.html" class="name">${esc(appName)}</a>
<nav aria-label="Site">${link(rootPrefix + 'features.html', 'Features', 'features')}${link(rootPrefix + 'packs.html', 'Packs', 'packs')}${link(rootPrefix + 'switching.html', 'Switching', 'switching')}${link(rootPrefix + 'faq.html', 'FAQ', 'faq')}${link(rootPrefix + 'docs/index.html', 'Docs', 'docs')}${config.projectURL ? link(config.projectURL, 'GitHub') : ''}<a class="b p" href="${rootPrefix}${stage === 'prerelease' ? download.href : 'install.html'}"${current === 'install' ? ' aria-current="page"' : ''}>${download.nav}</a></nav>
</div></header>`;
}

function footer(rootPrefix) {
  const license = openSource
    ? `${esc(appName)} is open source under the ${esc(config.license)} license.`
    : config.license ? `${esc(appName)} is free, under the ${esc(config.license)} license. Its source will be published with the first release.`
    : `${esc(appName)} is free. Its source will be published; the license is being chosen.`;
  return `<footer class="foot"><div class="wrap">
<span class="s">${license}</span>
<nav aria-label="Footer">${config.projectURL ? `<a href="${rootPrefix}install.html">Install</a>` : ''}<a href="${rootPrefix}features.html">Features</a><a href="${rootPrefix}faq.html">FAQ</a><a href="${rootPrefix}docs/index.html">Docs</a><a href="${rootPrefix}packs.html">Packs</a><a href="${rootPrefix}check.html">Script check</a><a href="${rootPrefix}changelog.html">Changelog</a><a href="${rootPrefix}privacy.html">Privacy</a></nav>
</div></footer>`;
}

/// An icon tile as the app draws one: the line icon on its symbol's color. Decoration, so a screen reader skips it.
function tile(name) {
  const d = ICONS[name];
  if (!d) throw new Error(`No line icon for ${name}: add it to Site/story/icons.js`);
  const [top, bottom] = tileFor(name);
  return `<span class="tile" style="--t:${top};--u:${bottom}" aria-hidden="true"><svg viewBox="0 0 24 24"><path d="${d}"/></svg></span>`;
}
const keyBody = (label, icon) => `<span class="in">${tile(icon)}<span class="lb">${esc(label)}</span></span>`;
const keyHue = (icon) => `--t:${tileFor(icon)[0]}`;

/// A starter pack's deck, drawn from its own file.
function deckPicture(packID, file) {
  const deck = JSON.parse(fs.readFileSync(path.join(root, 'Packs', packID, 'decks', file), 'utf8'));
  const at = (i) => deck.buttons.find((b) => b.position === i), icon = (b) => (b.icon || '').replace(/^sf:/, '');
  const keys = Array.from({ length: deck.rows * deck.columns }, (_, i) => { const b = at(i); return b ? `<span class="dk" style="${keyHue(icon(b))}">${keyBody(b.label, icon(b))}</span>` : '<span class="dk empty"></span>'; });
  const labels = deck.buttons.slice().sort((a, b) => a.position - b.position).map((b) => b.label).join(', ');
  return `<div class="deck" style="--cols:${deck.columns}" role="img" aria-label="${esc(`The ${deck.name} deck: ${labels}`)}">${keys.join('')}</div>`;
}

/// A pack's first deck as a thumbnail, the way the app's Decks list shows it: one dot of color a key.
function miniDeck(dir) {
  const decks = path.join(dir, 'decks');
  if (!fs.existsSync(decks)) return '';
  const deck = JSON.parse(fs.readFileSync(path.join(decks, fs.readdirSync(decks).filter((f) => f.endsWith('.json')).sort()[0]), 'utf8'));
  const dots = Array.from({ length: Math.min(4, deck.rows) * deck.columns }, (_, i) => { const b = deck.buttons.find((x) => x.position === i); return b ? `<i style="background:${tileFor(b.icon)[0]}"></i>` : '<i></i>'; });
  return `<span class="mini" style="grid-template-columns:repeat(${deck.columns},8px)" aria-hidden="true">${dots.join('')}</span>`;
}

/// Keys to press on the home page, with the packs' own names. One stops, to show what that looks like.
const TRY_KEYS = [['New vocal track', 'mic'], ['Print mix', 'square.and.arrow.up'], ['Loop on', 'repeat'], ['Marker', 'flag'],
  ['Consolidate clip', 'rectangle.compress.vertical'], ['Play or stop', 'playpause'], ['Send to RX', 'wand.and.stars', "It couldn't find the menu item RX Connect."], ['Save as next version', 'square.and.arrow.down']];
const tryKeys = () => TRY_KEYS.map(([label, icon, why]) => `<button type="button" class="dk" style="${keyHue(icon)}"${why ? ` data-why="${esc(why)}"` : ''}>${keyBody(label, icon)}</button>`).join('');

function fill(template, vars) {
  // <!--if:project--> needs a repository; <!--if:source--> and the like need that stage.
  let s = template.replace(/<!--if:(project|prerelease|source|released)-->([\s\S]*?)<!--\/if-->/g, (_, when, inner) => ((when === 'project' ? config.projectURL : when === stage) ? inner : ''));
  s = s.replace(/\{\{TILE:([\w.]+)\}\}/g, (_, name) => tile(name));
  for (const [k, v] of Object.entries(vars)) s = s.split(`{{${k}}}`).join(v);
  const left = s.match(/\{\{[A-Z_]+\}\}/);
  if (left) throw new Error(`Unfilled placeholder ${left[0]}`);
  return s;
}

function page({ title, body, rootPrefix, current, description, rel, css = [], bodyClass = 'r' }) {
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>${esc(title)} · ${esc(appName)}</title>
${description ? `<meta name="description" content="${esc(description)}">\n` : ''}${meta(rel, `${title} · ${appName}`, description)}<link rel="icon" href="${rootPrefix}icon.svg" type="image/svg+xml">
<link rel="stylesheet" href="${rootPrefix}styles.css">
${css.map((f) => `<link rel="stylesheet" href="${rootPrefix}${f}">\n`).join('')}${siteURL ? `<link rel="alternate" type="application/atom+xml" title="${esc(appName)} changelog" href="${siteURL}/changelog.xml">\n` : ''}</head>
<body>
<div class="${bodyClass}">
<a class="skip" href="#main">Skip to content</a>
${header(rootPrefix, current)}
<main id="main">
${body}
</main>
${footer(rootPrefix)}
</div>
<script src="${rootPrefix}site.js"></script>
</body>
</html>
`;
}

const subst = (s) => s.split('{{APP_NAME}}').join(appName);

// The first plain paragraph of a doc: not a heading, table, list, quote or code block.
function firstParagraph(src, title) {
  return src.split('\n\n').map((p) => p.trim()).find((p) => p && !/^(#|\||-|\*|>|```|<)/.test(p)) || `The ${title.toLowerCase()} reference.`;
}

/// The repository's notes say what each change was tried on, for the people working on it. The website leaves those
/// asides out: it says what things do, and never that something was tried when it wasn't.
export function published(text) {
  const tried = "(?:not yet|not|hasn't been|haven't been|haven't|none has been|never) (?:yet )?(?:been )?(?:tried|tested|seen|confirmed|run) (?:yet )?(?:in|on|with|there|against)\\b";
  return text
    // The website's own changes are no news to its readers.
    .replace(/^- (?:The )?[Ww]ebsite\b.*\n/gm, '').replace(/, and that none has been tried on a real Mac yet/g, '')
    // A whole sentence about it: "Not yet tried in Pro Tools."
    .replace(new RegExp(`(^|[.!?)] |\\| )${tried}(?:[^.|\\n]|\\.(?=\\d))*(?:\\.(?!\\d)|(?= \\|))`, 'gim'), '$1')
    .replace(/(^|[.!?)] |\| )(?:none|neither|nothing|the ones)\b(?:[^.|\n]|\.(?=\d))*\b(?:tried|run)\b(?:[^.|\n]|\.(?=\d))*(?:\.(?!\d)|:$)/gim, '$1')
    .replace(/ \(not yet tried[^)]*\)/g, '').replace(/ Tested against a stand-in[^.\n]*\./g, '').replace(/; not yet in Pro Tools/g, '')
    .replace(/ Tried on a Mac in the app's screen-check mode;[^\n]*?not yet tried there\./g, '').replace(/ Not yet tried on a Mac:$/gm, '')
    // The end of a sentence: "...; not yet tried in RX."
    .replace(new RegExp(`(?:;|,| and| but)+ ${tried}(?:[^.;|\\n]|\\.(?=\\d))*(?=\\.(?!\\d)|;| \\||$)`, 'gim'), '')
    .replace(/; other versions, real-time bounces, MP3 and M4A haven't been tried/g, '')
    .replace(/([.!?)]) {2,}(?=\S)/g, '$1 ').replace(/ +$/gm, '');
}

function docPage(file, title) {
  const src = published(subst(fs.readFileSync(path.join(root, 'docs', file + '.md'), 'utf8')));
  const nav = docs.map(([f, t]) => `<a href="${f}.html"${f === file ? ' class="on" aria-current="page"' : ''}>${t}</a>`).join('');
  const intro = firstParagraph(src, title);
  return page({
    title, rootPrefix: '../', current: 'docs', rel: `docs/${file}.html`, description: intro.replace(/[`*]/g, '').replace(/\[([^\]]+)\]\([^)]*\)/g, '$1').split(/(?<=\.)\s/)[0],
    body: `<div class="docs wrap"><nav aria-label="Docs">${nav}</nav><article class="prose">${markdown(src)}</article></div>`,
  });
}

const DOC_ICONS = { 'user-guide': 'book', 'getting-started-pro-tools': 'waveform', 'getting-started-logic': 'pianokeys', 'getting-started-live': 'square.grid.3x3', 'getting-started-rx': 'bandage', 'getting-started-cubase': 'waveform.path',
  'voice-control': 'mic', 'ai-agents': 'wand.and.stars', 'pro-tools-sdk': 'bolt', 'known-issues': 'magnifyingglass', compatibility: 'checkmark', migration: 'square.and.arrow.down', 'command-format': 'list.bullet', 'script-api': 'curlybraces',
  'soundflow-scripts': 'doc.on.doc', actions: 'cursorarrow.click', packs: 'shippingbox', themes: 'paintpalette', shortcuts: 'keyboard', building: 'desktopcomputer' };

function docsIndex() {
  const cards = docs.map(([f, t]) => {
    const src = fs.readFileSync(path.join(root, 'docs', f + '.md'), 'utf8');
    const first = firstParagraph(src, t);
    const summary = first.replace(/`/g, '').replace(/\*\*/g, '').split(/(?<=\.)\s/)[0];
    // "../docs/" so the links also work when the index is served at /docs, without a trailing slash.
    return `<a class="c doccard" href="../docs/${f}.html">${tile(DOC_ICONS[f] || 'book')}<h2>${t}</h2><p class="s">${inline(subst(summary))}</p></a>`;
  }).join('\n');
  return page({
    title: 'Docs', rootPrefix: '../', current: 'docs', rel: 'docs/index.html', description: `How to use ${appName}: macros, scripts, decks, triggers, packs and themes.`,
    body: `<section class="k wrap" style="padding:56px 24px 72px"><div class="k" style="gap:8px;margin-bottom:12px"><div class="m">Documentation</div><h1 class="big">Docs</h1></div><div class="w" style="gap:16px">${cards}</div></section>`,
  });
}

// Pack files and index.json written by `sonicflow-cli pack-index Packs/* --out .build/pack-index`. Optional.
const packIndexDir = path.join(root, '.build', 'pack-index');
const packIndex = fs.existsSync(path.join(packIndexDir, 'index.json')) ? JSON.parse(fs.readFileSync(path.join(packIndexDir, 'index.json'), 'utf8')) : null;
// An index left from an earlier build would offer old pack files for download.
for (const p of packIndex?.packs ?? []) {
  const manifest = path.join(root, 'Packs', p.id, 'pack.json');
  const current = fs.existsSync(manifest) ? JSON.parse(fs.readFileSync(manifest, 'utf8')).version : null;
  if (current && current !== p.version) console.warn(`warning: the pack index has ${p.id} ${p.version} but Packs has ${current}. Run sonicflow-cli pack-index Packs/* --out .build/pack-index first.`);
}

/// "About 100: 47 Pro Tools, 28 Logic Pro, 22 Ableton Live", counted from the starter packs.
const plural = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`;

function commandCount(packID) {
  const dir = path.join(root, 'Packs', packID, 'commands');
  return fs.existsSync(dir) ? fs.readdirSync(dir).filter((f) => /\.(json|js)$/.test(f)).length : 0;
}

/// What each DAW starter pack is for, by job, and what it needs, from each getting-started guide's Before you start.
/// Every job named here has a command in the pack; check them when a pack changes.
const PACK_JOBS = {
  'logic-pro-starter': {
    jobs: 'record with autopunch, count-in and cycle, keep what you just played with Capture as recording, and set the buffer small for tracking or large for mixing; comp with Quick Swipe, open take folders, step through takes, and flatten and merge them; new audio, instrument and MIDI tracks, duplicate, rename, hide and unhide, and track alternatives; track, folder and summing stacks, groups, and track on or off to free the CPU; add any plug-in by name (Logic 11.1 and later), copy and paste channel strip settings, show plug-in windows, and set automation to Off, Read, Touch or Latch on one track or all of them; split, join, crop, shuffle, nudge, quantize, reverse, normalize region gain, and bounce regions or a track in place; add, rename and delete markers and jump between them; track and waveform zoom, with keys that follow your Logic version; screensets 1 to 9; bounce the project, export all tracks, and save as the next version (Mix v12 becomes Mix v13)',
    needs: "menus in English and Logic's default key commands; Logic 11 or later, and on Logic 11, Settings > Advanced > Enable Complete Features",
    guide: 'getting-started-logic',
  },
  'ableton-live-starter': {
    jobs: "switch between Session and Arrangement, and show the mixer, browser, clip, device and info views; record into the Arrangement or Session, arm and solo tracks, take lanes, the metronome, and launch quantization off, 1 bar or 1/16; stop a track's clips and insert scenes; load any device or plug-in by name, hot-swap, and show plug-in windows; insert audio, MIDI and return tracks, group and ungroup, fold, freeze, and turn tracks 1 to 8 on or off; split, consolidate, crop, reverse, fades, quantize, cut, copy, paste, delete, duplicate and insert time, undo history, and grid and snap; link and unlink tracks; slice audio or convert its harmony, melody or drums to a new MIDI track; set the loop and the start and end markers, add locators, follow playback and zoom; bounce in place or to a new track, export audio, collect all and save, and save as the next version",
    extra: 'A second pack works through AbletonOSC: transport, scenes, markers by name, and track volume, pan, mute, solo and arm on keys and phone faders that follow Live.',
    needs: "menus in English and Live's default shortcuts; Live 12 (Live 11 works, less a few keys); Use Tab to Move Focus off; on Live 11, the Computer MIDI Keyboard off for letter-key commands. For the OSC pack, AbletonOSC in Live 11 or later",
    guide: 'getting-started-live',
  },
  'izotope-rx-starter': {
    jobs: 'open any of 21 modules, such as De-click, De-hum, Spectral De-noise, Dialogue Isolate, Mouth De-click and De-reverb, or render one with its current settings without opening it; Repair Assistant, Learn Voice or Spectral De-noise, and Suggest De-hum; find similar events and step through them; the selection tools, preview and preview bypass, Instant Process, Module Chain and the Batch Processor; send RX Connect clips back to your DAW, and export. With the Pro Tools starter, Send to RX and Render RX Connect make the round trip',
    needs: "the RX Audio Editor 10, 11 or 12, Standard or Advanced (RX Elements has no editor); RX's default shortcuts; menus in English for Send to RX",
    guide: 'getting-started-rx',
  },
  'cubase-starter': {
    jobs: 'start, stop, record and cycle, the metronome and punch in and out; go to or set markers 1 to 9, next and previous marker, the locators, and loop the selection; record-enable, mute and solo; split at the cursor or a range, duplicate, repeat, delete time and insert silence, snap and auto-scroll; find a track, rename events, enter a tempo; and save, save as, and save new version',
    extra: 'The Nuendo starter has the same commands for Nuendo. Both recognise any version, so an upgrade to the next Cubase or Nuendo keeps your decks and triggers working.',
    needs: "Steinberg's default key commands, and a numeric keypad for Record, Stop, Cycle and the locators",
    guide: 'getting-started-cubase',
  },
};

const PACK_DECK = { 'pro-tools-starter': '1-tracking.json', 'logic-pro-starter': '1-tracking.json', 'ableton-live-starter': '1-arrange.json', 'cubase-starter': '1-essentials.json', 'izotope-rx-starter': '1-repair.json' };

/// A card for a DAW starter pack other than Pro Tools (which has a hand-written one): what it does by job, its decks and what it needs.
function packStrip(packID, title) {
  const dir = path.join(root, 'Packs', packID);
  if (!fs.existsSync(path.join(dir, 'pack.json'))) return '';
  const decks = fs.existsSync(path.join(dir, 'decks')) ? fs.readdirSync(path.join(dir, 'decks')).filter((f) => f.endsWith('.json')).sort()
    .map((f) => { try { return JSON.parse(fs.readFileSync(path.join(dir, 'decks', f), 'utf8')); } catch { return null; } })
    .filter((d) => d && !d.parentID).map((d) => d.name) : [];
  const n = commandCount(packID);
  const job = PACK_JOBS[packID];
  const what = job ? job.jobs : 'commands for its menus and keys';
  const deckText = decks.length ? ` ${decks.length === 1 ? 'Deck' : 'Decks'}: ${decks.join(', ')}.` : '';
  const extra = job && job.extra ? ` ${job.extra}` : '';
  const needs = job ? `<p class="s"><strong>Needs:</strong> ${esc(job.needs)}. <a href="docs/${esc(job.guide)}.html">First ten minutes<span class="vh"> with ${esc(title)}</span></a>.</p>` : '';
  const id = esc(packID.replace(/-starter$/, ''));
  return `<div class="c pack" id="${id}">${deckPicture(packID, PACK_DECK[packID])}<div class="k"><h3><a href="#${id}">${esc(title)}</a></h3>`
    + `<p class="s">${plural(n, 'command')}${decks.length > 1 ? ` and ${plural(decks.length, 'deck')}` : ''}. <a href="packs.html#${esc(packID)}">See every command<span class="vh"> for ${esc(title)}</span></a>.</p>${needs}`
    + `<details class="cmds"><summary>What it covers<span class="vh"> in the ${esc(title)} pack</span></summary><p class="s">${esc(what[0].toUpperCase() + what.slice(1))}.${esc(deckText)}${esc(extra)}</p></details></div></div>`;
}

/// Structured data for search engines: a free macOS app, at no price, for everyone.
function appStructuredData() {
  const data = {
    '@context': 'https://schema.org', '@type': 'SoftwareApplication', name: appName, url: `${siteURL}/`,
    applicationCategory: 'MultimediaApplication', operatingSystem: 'macOS 14 or later',
    description: 'Macros and button decks, on Stream Deck and phones, for your DAW and every other Mac app. Free for everyone, forever.',
    offers: { '@type': 'Offer', price: '0', priceCurrency: 'USD' },
  };
  if (config.license) data.license = `https://spdx.org/licenses/${config.license}-only.html`;
  return `<script type="application/ld+json">${JSON.stringify(data).replace(/</g, '\\u003c')}</script>\n`;
}

/// Every JSON file in the packs, which `sonicflow-cli lint` checks before a deploy.
function packFileCount() {
  let n = 0;
  const walk = (d) => { for (const e of fs.readdirSync(d, { withFileTypes: true })) {
    if (e.isDirectory()) walk(path.join(d, e.name)); else if (/\.(json|js)$/.test(e.name)) n += 1; } };
  walk(path.join(root, 'Packs'));
  return n;
}

/// What every build checks, dated by the last commit so building the same commit twice gives the same page.
function checkedStrip() {
  let date = '';
  try { date = execFileSync('git', ['log', '-1', '--format=%cs'], { cwd: root, encoding: 'utf8' }).trim(); } catch {}
  const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(date);
  const when = m ? `${Number(m[3])} ${months[Number(m[2]) - 1]} ${m[1]}` : 'each build';
  return `<p class="s checked"><span class="mark" aria-hidden="true"></span><span><strong>Checked on every build</strong>, last on ${when}: all ${packFileCount().toLocaleString('en-US')} pack files pass SonicFlow's linter, which checks every step's settings, keys and icons, and every deck's keys, so a typo doesn't ship. `
    + `On your Mac, Troubleshooting's update check looks for every menu item and control a pack uses, without running anything (<a href="docs/compatibility.html">compatibility</a>).</span></p>`;
}

/// The color tile the app puts behind an SF Symbol: the gradient's top and bottom, read from Engine/SymbolHue.swift
/// so the site's keys match the app's.
const hues = (() => {
  const src = fs.readFileSync(path.join(root, 'Engine/SymbolHue.swift'), 'utf8');
  const table = (name) => Object.fromEntries([...(new RegExp(`var ${name}: String \\{([\\s\\S]*?)\\n    \\}`).exec(src)?.[1] ?? '').matchAll(/case \.(\w+): return "(#\w+)"/g)].map((m) => [m[1], m[2]]));
  const map = (name) => Object.fromEntries([...(new RegExp(`static let ${name}: \\[String: SymbolHue\\] = \\[([\\s\\S]*?)\\n    \\]`).exec(src)?.[1] ?? '').matchAll(/"([\w.]+)": \.(\w+)/g)].map((m) => [m[1], m[2]]));
  const t = { top: table('top'), bottom: table('bottom'), exact: map('exact'), families: map('families') };
  if (!t.top.slate || !t.bottom.slate || !t.exact['s.circle'] || !t.families.scissors) throw new Error('Could not read the tile colors from Engine/SymbolHue.swift');
  return t;
})();
export function tileFor(icon) {
  const name = (icon || '').replace(/^sf:/, ''), parts = name.split('.');
  let hue = hues.exact[name];
  while (!hue && parts.length) { hue = hues.families[parts.join('.')]; parts.pop(); }
  return [hues.top[hue ?? 'slate'], hues.bottom[hue ?? 'slate']];
}

/// The decks the home page's 3D story shows, from the packs' own files: twelve keys each, null where a key is empty.
function storyDecks() {
  const read = (file) => {
    const deck = JSON.parse(fs.readFileSync(path.join(root, 'Packs', file), 'utf8'));
    return Array.from({ length: 12 }, (_, i) => { const k = deck.buttons.find((x) => x.position === i); return k ? { label: k.label, icon: k.icon || '', tile: tileFor(k.icon) } : null; });
  };
  return { pt: read('pro-tools-starter/decks/4-delivery.json'), logic: read('logic-pro-starter/decks/1-tracking.json'), live: read('ableton-live-starter/decks/1-arrange.json') };
}

function packCounts() {
  const dir = path.join(root, 'Packs');
  const names = { 'com.avid.ProTools': 'Pro Tools', 'com.apple.logic10': 'Logic Pro', 'com.ableton.live': 'Ableton Live', 'com.izotope.RX': 'iZotope RX', 'com.steinberg.cubase': 'Cubase', 'com.steinberg.nuendo': 'Nuendo' };
  let total = 0;
  const parts = [];
  for (const d of fs.readdirSync(dir).sort()) {
    const mf = path.join(dir, d, 'pack.json');
    if (!fs.existsSync(mf)) continue;
    const m = JSON.parse(fs.readFileSync(mf, 'utf8'));
    const n = fs.existsSync(path.join(dir, d, 'commands')) ? fs.readdirSync(path.join(dir, d, 'commands')).filter((f) => /\.(json|js)$/.test(f)).length : 0;
    total += n;
    // A DAW's starter pack is named by its app; any other pack for that app (such as Live over OSC) by its own name.
    if (names[m.app]) parts.push([n, d.endsWith('-starter') ? names[m.app] : m.name]);
  }
  parts.sort((a, b) => b[0] - a[0]);
  return `About ${Math.round(total / 10) * 10}: ${parts.map(([n, a]) => `${n} ${a}`).join(', ')}`;
}

function packsPage() {
  const dir = path.join(root, 'Packs');
  const rows = fs.readdirSync(dir).filter((d) => fs.existsSync(path.join(dir, d, 'pack.json'))).sort().map((d) => {
    const m = JSON.parse(fs.readFileSync(path.join(dir, d, 'pack.json'), 'utf8'));
    const count = (sub) => (fs.existsSync(path.join(dir, d, sub)) ? fs.readdirSync(path.join(dir, d, sub)).filter((f) => /\.(json|js)$/.test(f)).length : 0);
    const perms = (m.permissions || []).map((p) => `<span class="t">${esc(p)}</span>`).join(' ');
    const entry = packIndex && packIndex.packs.find((e) => e.id === m.id);
    const get = entry ? `<a class="b" href="packs/${esc(entry.url)}" download>Download<span class="vh"> ${esc(m.name)}</span></a>` : '';
    // Every command in the pack, read from its files: JSON macros, and scripts with a JSON header.
    const cmdDir = path.join(dir, d, 'commands');
    const cmds = fs.existsSync(cmdDir) ? fs.readdirSync(cmdDir).sort().map((f) => {
      const text = fs.readFileSync(path.join(cmdDir, f), 'utf8');
      try { return JSON.parse(f.endsWith('.js') ? /\/\* @command\n([\s\S]*?)\n\*\//.exec(text)[1] : text); } catch { return null; }
    }).filter(Boolean).sort((a, b) => a.name.localeCompare(b.name, undefined, { numeric: true })) : [];
    const list = cmds.length ? `<details class="cmds"><summary>${plural(cmds.length, 'command')}<span class="vh"> in ${esc(m.name)}</span></summary><ul>${cmds.map((c) => `<li><strong>${esc(c.name)}</strong>${c.description ? ` <span class="s">${esc(published(c.description))}</span>` : ''}</li>`).join('')}</ul></details>` : '';
    return `<div class="row" id="${esc(d)}">${miniDeck(path.join(dir, d))}<div class="k g" style="gap:2px"><strong>${esc(m.name)}</strong><span class="s">${esc(published(m.description || ''))}</span>${(m.changes || [])[0] ? `<span class="s" style="font-size:13px"><strong style="color:#EDF2F5">New in ${esc(m.changes[0].version)}:</strong> ${m.changes[0].notes.map((n) => esc(published(n))).join(' ')}</span>` : ''}${(m.tags || []).length ? `<span class="s" style="font-family:'IBM Plex Mono',monospace;font-size:12px">${m.tags.map((t) => '#' + esc(t)).join(' ')}</span>` : ''}${list}</div>${perms}<span class="t">${plural(count('commands'), 'command')}</span>${count('decks') ? `<span class="t">${plural(count('decks'), 'deck')}</span>` : ''}<span class="t">v${esc(m.version)}</span>${get}</div>`;
  }).join('\n');
  const where = config.projectURL
    ? `Share your own by opening a pull request that adds a folder to <a href="${esc(config.projectURL)}">the Packs folder</a>.`
    : '';
  return page({
    title: 'Packs', rootPrefix: '', current: 'packs', rel: 'packs.html', description: `Commands and decks for Pro Tools and other apps, ready to install in ${appName}.`,
    body: `<section class="k wrap" style="padding:56px 24px 72px"><div class="k" style="gap:8px;margin-bottom:12px"><div class="m">Packs</div><h1 class="big">Packs</h1><p class="s" style="font-size:17px;max-width:640px">Packs bundle commands and decks for an app. ${stage === 'released' ? `These ship with ${esc(appName)}; install them from the Library.` : `${stage === 'source' ? 'They come with' : 'These will ship with'} ${esc(appName)}.`}${packIndex ? ` To add another source of packs, give ${esc(appName)} the address of its <code>index.json</code> in Library &gt; Browse packs. This site's index is <a href="packs/index.json">packs/index.json</a>.` : ''} ${where} <a href="docs/packs.html">How to make a pack</a>.</p></div><div>${rows}</div></section>`,
  });
}

function prosePage(file, title, rel, description) {
  const rootPrefix = '';
  return page({ title, rootPrefix, rel, description, body: `<div class="wrap" style="padding:56px 24px 72px"><article class="prose">${markdown(published(subst(fs.readFileSync(file, 'utf8'))))}</article></div>` });
}

// MARK: Script check

// The same rules the app's SoundFlow import uses, read from its source so the two can't drift.
export function soundflowRules() {
  const src = fs.readFileSync(path.join(root, 'Engine/SoundFlowScript.swift'), 'utf8');
  const str = (q) => JSON.parse(`"${q}"`);
  const messages = {};
  for (const m of src.matchAll(/let (\w+) = "((?:[^"\\]|\\.)*)"/g)) messages[m[1]] = str(m[2]);
  const missing = [];
  for (const m of src.matchAll(/for n in \[([^\]]+)\] \{ m\[n\] = (\w+) \}/g)) {
    for (const n of m[1].match(/"[^"]+"/g)) missing.push([JSON.parse(n), messages[m[2]]]);
  }
  // Single rules: m["name"] = message or m["name"] = "text".
  for (const m of src.matchAll(/m\["(\w+)"\] = (?:(\w+)|"((?:[^"\\]|\\.)*)")\n/g)) missing.push([m[1], m[2] ? messages[m[2]] : str(m[3])]);
  missing.sort((a, b) => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0));
  const extra = [...src.matchAll(/\(#"(.+?)"#,\s*"((?:[^"\\]|\\.)*)"\)/g)].map((m) => [m[1], str(m[2])]);
  const looks = (src.match(/func looksLikeSoundFlow[\s\S]*?range\(of: #"(.+?)"#/) || [])[1];
  const names = (/proToolsNames: Set<String> = \[([\s\S]*?)\n    \]/.exec(src) || ['', ''])[1].match(/\w+/g) || [];
  if (!missing.length || !extra.length || !names.length || !looks || missing.some(([, why]) => !why)) throw new Error('Could not read the SoundFlow rules from Engine/SoundFlowScript.swift');
  return { missing, extra, looks, names };
}

// Runs in the browser. Mirrors SoundFlowScript.report line for line.
function checkScript(rules, source) {
  const out = [];
  source.split('\n').forEach((line, i) => {
    const code = line.split('//')[0];
    const notes = [];
    for (const [name, why] of rules.missing) if (new RegExp('\\.' + name + '\\b').test(code)) notes.push(name + ': ' + why);
    for (const [pattern, why] of rules.extra) if (new RegExp(pattern).test(code)) notes.push(why);
    for (const m of code.matchAll(/sf\.ui\.proTools\.([A-Za-z_]\w*)/g)) {
      const note = 'sf.ui.proTools.' + m[1] + " isn't supported yet. Use menuClick, a window lookup or a keyboard step instead.";
      if (!rules.names.includes(m[1]) && !rules.missing.some(([n]) => n === m[1]) && !notes.includes(note)) notes.push(note);
    }
    for (const n of notes) out.push({ line: i + 1, note: n });
  });
  return out;
}

function checkPage() {
  const rules = soundflowRules();
  const body = `<div class="wrap" style="padding:56px 24px 72px"><div class="k" style="gap:20px;max-width:760px">
<div class="k" style="gap:8px"><div class="m">Coming from SoundFlow?</div><h1 class="big">Will my script run?</h1>
<p class="s" style="font-size:17px">Paste a SoundFlow script to see which lines ${esc(appName)} can't run yet. It's the same check the app runs when you import a script. The check runs in this page; nothing you paste is sent anywhere.</p></div>
<label class="k" style="gap:6px" for="src"><span style="font-weight:600">SoundFlow script</span>
<textarea id="src" class="code" rows="14" spellcheck="false" autocapitalize="off" placeholder="sf.ui.proTools.appActivateMainWindow();&#10;sf.ui.proTools.menuClick({ menuPath: [&quot;Track&quot;, &quot;New...&quot;] });"></textarea></label>
<div class="w" style="gap:12px"><button class="b p" type="button" id="go">Check script</button></div>
<div id="result" class="k" style="gap:10px" role="status" aria-live="polite" tabindex="-1"></div>
<p class="s" style="font-size:14px">A clean result means none of the lines uses a call on the list of things ${esc(appName)} can't do yet. Once it's imported, Dry run checks each step against your own Pro Tools before anything is clicked. <a href="docs/soundflow-scripts.html">See which calls are covered</a> and <a href="docs/migration.html">how to bring scripts across</a>.</p>
</div></div>
<script>
const RULES = ${JSON.stringify(rules).replace(/</g, '\\u003c')};
${checkScript.toString()}
const esc = (s) => s.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);
document.getElementById('go').addEventListener('click', () => {
  const src = document.getElementById('src').value, box = document.getElementById('result');
  if (!src.trim()) { box.innerHTML = '<p><span class="mark fix pop" aria-hidden="true"></span>Paste a script first.</p>'; document.getElementById('src').focus(); return; }
  const found = checkScript(RULES, src);
  const hint = new RegExp(RULES.looks).test(src) ? '' : "<p class=\\"s\\">This doesn't look like a SoundFlow script: it has no sf.ui, sf.keyboard or sf.wait calls.</p>";
  box.innerHTML = hint + (found.length
    ? '<p><span class="mark fix pop" aria-hidden="true"></span><strong>' + found.length + (found.length === 1 ? ' line needs' : ' lines need') + ' a change.</strong></p><ul class="checklist">' + found.map((f) => '<li class="pop"><span class="mark fix" aria-hidden="true"></span><span class="m">Line ' + f.line + '</span> ' + esc(f.note) + '</li>').join('') + '</ul>'
    : '<p><span class="mark pop" aria-hidden="true"></span><strong>No lines on the list of things ' + ${JSON.stringify(appName)} + " can't run yet.</strong></p>");
  box.focus();
});
</script>`;
  return page({ title: 'Will my SoundFlow script run?', rootPrefix: '', rel: 'check.html', body,
    description: `Paste a SoundFlow script to see which lines ${appName} can't run yet. Runs in your browser.` });
}

// MARK: Write

export function build() {
  fs.rmSync(out, { recursive: true, force: true });
  pages.length = 0;
  fs.mkdirSync(path.join(out, 'docs'), { recursive: true });
  // Before a release there is no version to download, so the line says where things stand instead.
  const details = (stage === 'released'
    ? [`Version ${version}`, 'macOS 14 or later', 'Apple silicon and Intel', config.notarized ? 'Signed and notarized by Apple' : '']
    : stage === 'source' ? ['Free', config.license ? `${config.license} license` : '', 'macOS 14 or later']
      : ['Not released yet', 'will need macOS 14 or later']).filter(Boolean).join(' · ');
  const vars = {
    RELEASE_STATE: { released: `Version ${version}, to download`, source: `Version ${version}, built from its source`, prerelease: 'Not released yet' }[stage],
    INSTALL_LEAD: stage === 'released' ? 'Download it, give it one permission and pick your DAW. The install page takes you through each step.'
      : 'Paste one block into Terminal and your Mac builds it in a few minutes. The install page takes you through each step.',
    APP_NAME: esc(appName), VERSION: esc(version), ROOT: '', PROJECT_URL: esc(config.projectURL || ''),
    DOWNLOAD_HREF: esc(download.href), DOWNLOAD_LABEL: download.label,
    CTA_TEXT: 'It hasn\'t run on a Mac yet. Read <a href="changelog.html">what\'s built</a>, browse <a href="packs.html">the packs</a>, or <a href="check.html">check a SoundFlow script</a> now.'
      + (siteURL ? ' There\'s no mailing list: follow <a href="changelog.xml">the changelog feed</a> to hear when it\'s released.' : ''),
    PACK_COUNTS: packCounts(),
    PT_COUNT: `${commandCount('pro-tools-starter')} commands`,
    DAW_PACKS: packStrip('logic-pro-starter', 'Logic Pro') + packStrip('ableton-live-starter', 'Ableton Live') + packStrip('cubase-starter', 'Cubase and Nuendo') + packStrip('izotope-rx-starter', 'iZotope RX'),
    CHECKED: checkedStrip(),
    LOGIC_COUNT: String(commandCount('logic-pro-starter')), LIVE_COUNT: String(commandCount('ableton-live-starter')),
    SOURCE_ROW: openSource ? `Open, ${esc(config.license)} license` : (config.license ? `${esc(config.license)} license; source published at release` : 'To be published at release; license not chosen yet'),
    FREE_SHORT: openSource ? 'Free and open source.' : 'Free.',
    STATUS: stage !== 'prerelease' ? esc(details) : `Pre-release. <a href="changelog.html">See what's built</a>${siteURL ? ' or <a href="changelog.xml">follow the changelog feed</a>' : ''}.`,
    FREE_ANSWER: openSource ? 'The source is open, so you can read it and build it yourself.'
      : (config.projectURL ? 'The source is public, so you can read it and build it yourself.' : 'The source code will be public when it\'s released.'),
    HEADER: header('', 'home'), FOOTER: footer(''),
    META: meta('index.html', `${appName}: free Pro Tools, Logic and Stream Deck automation for Mac`, `Macros and button decks, on Stream Deck and phones, for Pro Tools (through Avid's scripting SDK too), Logic Pro, Ableton Live and every other Mac app. ${openSource ? 'Free and open source.' : 'Free.'}`)
      + (siteURL ? `<link rel="alternate" type="application/atom+xml" title="${esc(appName)} changelog" href="${siteURL}/changelog.xml">\n` : '')
      + (siteURL ? appStructuredData() : ''),
    DOWNLOAD_DETAILS: esc(details), TRY_KEYS: tryKeys(), PT_DECK: deckPicture('pro-tools-starter', PACK_DECK['pro-tools-starter']),
    TRY_HOME: `<button type="button" class="dk" id="try" style="${keyHue('folder')}">${keyBody('Open my home folder', 'folder')}</button>`,
    DECKS: JSON.stringify(storyDecks()).replace(/</g, '\\u003c'),
    CUBASE_COUNT: String(commandCount('cubase-starter')), RX_COUNT: String(commandCount('izotope-rx-starter')),
    PT_NUMBER: String(commandCount('pro-tools-starter')),
    LICENSE_WORD: config.license ? `${esc(config.license)} license` : 'License being chosen',
  };
  const template = (f) => fill(fs.readFileSync(path.join(site, f), 'utf8'), vars);
  fs.writeFileSync(path.join(out, 'index.html'), template('index.html'));
  for (const [file, title, description] of [
    ['features.html', 'Features', `What ${appName} does: macros, decks, triggers and scripts, and what each starter pack covers.`],
    ['switching.html', 'Coming from SoundFlow', `How ${appName} and SoundFlow compare, and how to bring your scripts across.`],
    ['faq.html', 'Questions', `Pro Tools, Logic Pro, Ableton Live, Stream Decks, permissions and price: questions about ${appName}, answered.`],
  ]) fs.writeFileSync(path.join(out, file), page({ title, rootPrefix: '', current: file.replace('.html', ''), rel: file, description, body: template(file) }));
  // How to install it, once there is something to install.
  if (config.projectURL) {
    fs.writeFileSync(path.join(out, 'install.html'), page({
      title: `Install ${appName}`, rootPrefix: '', current: 'install', rel: 'install.html', css: ['home.css', 'install.css'], bodyClass: 'r home',
      description: `How to install ${appName} on your Mac: what you need, the commands to paste, the permission it asks for, and your first command.`,
      body: template('install.html'),
    }));
    fs.copyFileSync(path.join(site, 'install.css'), path.join(out, 'install.css'));
  }
  for (const d of ['story', 'app', 'art']) fs.cpSync(path.join(site, d), path.join(out, d), { recursive: true });
  for (const f of ['styles.css', 'site.js', 'home.css', 'icon.svg', 'social.png', 'phone-deck.png', 'phone-surface.png', 'phone-lists.png']) fs.copyFileSync(path.join(site, f), path.join(out, f));
  fs.cpSync(path.join(site, 'fonts'), path.join(out, 'fonts'), { recursive: true });
  for (const [f, t] of docs) fs.writeFileSync(path.join(out, 'docs', f + '.html'), docPage(f, t));
  fs.writeFileSync(path.join(out, 'docs', 'index.html'), docsIndex());
  fs.writeFileSync(path.join(out, 'packs.html'), packsPage());
  fs.writeFileSync(path.join(out, 'check.html'), checkPage());
  if (packIndex) fs.cpSync(packIndexDir, path.join(out, 'packs'), { recursive: true });
  fs.writeFileSync(path.join(out, 'changelog.html'), prosePage(path.join(root, 'CHANGELOG.md'), 'Changelog', 'changelog.html', `What changed in each version of ${appName}.`));
  fs.writeFileSync(path.join(out, 'privacy.html'), prosePage(path.join(site, 'privacy.md'), 'Privacy', 'privacy.html', `${appName} has no account, no analytics and no telemetry.`));
  // Served for any missing path by most static hosts. Absolute links, since it can show at any depth.
  const notFound = page({ title: 'Page not found', rootPrefix: '/', body: `<section class="k wrap" style="padding:72px 24px;gap:12px"><div class="m">404</div><h1 class="big">That page isn't here</h1><p class="s" style="font-size:17px">It may have moved. Try <a href="/docs/index.html">the docs</a> or <a href="/index.html">the home page</a>.</p></section>` });
  fs.writeFileSync(path.join(out, '404.html'), notFound);
  if (siteURL) {
    fs.writeFileSync(path.join(out, 'sitemap.xml'), `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${pages.map((u) => `<url><loc>${u}</loc></url>`).join('\n')}\n</urlset>\n`);
    fs.writeFileSync(path.join(out, 'changelog.xml'), changelogFeed());
    fs.writeFileSync(path.join(out, 'robots.txt'), `User-agent: *\nAllow: /\nSitemap: ${siteURL}/sitemap.xml\n`);
  }
  return out;
}

/// An Atom feed of the changelog, one entry per version heading, so people can hear about a release without
/// giving an email address. Dates come from git: when the changelog last changed, and when each version first
/// appeared in it, so building the same commit twice gives the same feed.
export function changelogFeed() {
  const file = path.join(root, 'CHANGELOG.md');
  const git = (args) => { try { return execFileSync('git', args, { cwd: root, encoding: 'utf8' }).trim(); } catch { return ''; } };
  const now = new Date().toISOString().replace(/\.\d+Z$/, 'Z');
  const updated = git(['log', '-1', '--format=%cI', '--', 'CHANGELOG.md']) || now;
  const sections = published(subst(fs.readFileSync(file, 'utf8'))).split(/^## /m).slice(1);
  const entries = sections.map((sec) => {
    const [heading, ...rest] = sec.split('\n');
    const name = heading.trim();
    const slug = name.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
    const first = git(['log', '--reverse', '--format=%cI', '-S', `## ${name}`, '--', 'CHANGELOG.md']).split('\n')[0];
    const when = name === 'Unreleased' ? updated : (first || updated);
    const title = name === 'Unreleased' ? 'Not released yet: what\'s built so far' : `${appName} ${name}`;
    return `<entry>
<title>${esc(title)}</title>
<id>${siteURL}/changelog.html#${slug}</id>
<link href="${siteURL}/changelog.html"/>
<updated>${when}</updated>
<content type="html">${esc(markdown(rest.join('\n')))}</content>
</entry>`;
  });
  return `<?xml version="1.0" encoding="utf-8"?>
<feed xmlns="http://www.w3.org/2005/Atom" xml:base="${siteURL}/">
<title>${esc(appName)} changelog</title>
<id>${siteURL}/changelog.xml</id>
<link rel="self" href="${siteURL}/changelog.xml"/>
<link href="${siteURL}/changelog.html"/>
<updated>${updated}</updated>
<author><name>${esc(appName)}</name></author>
${entries.join('\n')}
</feed>
`;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  console.log(`Built ${path.relative(root, build())} (version ${version})`);
}
