// SonicFlow remote: turns a phone or tablet into a control surface for the Mac it was loaded from.
// Screens follow the Screens design: Mobile deck, Mobile mixer and Mobile pairing.
// No framework. All text from the Mac is set with textContent, never parsed as HTML.

interface SurfaceButton { position: number; label: string; color?: string; textColor?: string; icon?: string; opensDeck?: string; active: boolean; failed?: boolean; running?: boolean }
interface DeckView { id: string; name: string; rows: number; columns: number; parentID?: string; buttons: SurfaceButton[]; app?: string; appName?: string }
interface Running { runID: string; name: string; detail: string }
interface Channel { id: string; name: string; volumeDB: number; muted: boolean; soloed: boolean }
interface Snapshot {
  macName: string; room?: string; appName: string; decks: DeckView[]; activeDeckID?: string;
  running: Running[]; transport: boolean; mixer: Channel[]; theme: Record<string, string>;
  /** data: URLs for icons the phone can't draw itself: SF Symbols and image files on the Mac. */
  icons?: Record<string, string>;
  /** The gradient, top and bottom, behind each SF Symbol on a key without a color of its own. */
  iconTiles?: Record<string, [string, string]>;
  surfaces?: SurfaceView[];
  /** The app being worked in: its decks, and decks for any app, are tabs; the rest wait under More decks. */
  workingApp?: string;
}
interface LayoutItem {
  id: string; kind: 'button' | 'fader' | 'label' | 'group' | 'image' | 'xyPad' | 'textField' | 'list'; x: number; y: number; width: number; height: number; label: string;
  color?: string; textColor?: string; icon?: string; active?: boolean; failed?: boolean; running?: boolean; value?: number;
  /** A deck ID, or "surface:" and a surface ID, shown when pressed instead of running a command. */
  opens?: string;
  /** Faders: percent (the default), midi, decibels or pan. */
  format?: string;
  /** Faders that spring back to the middle and send how far they moved. */
  relative?: boolean;
  touch?: 'jump' | 'drag';
  release?: boolean;
  /** Text fields: the keyboard to show. */
  keyboard?: 'text' | 'number' | 'timecode';
  /** XY pads: the point's height, 0 at the bottom. `value` is across. */
  valueY?: number;
  /** Lists: the rows, and which is selected. A tap sends the row's place. */
  rows?: { title: string; selected?: boolean }[];
}
/** A surface laid out in the Mac's surface designer, in points of the screen it was drawn for. */
interface SurfaceView { id: string; name: string; width: number; height: number; items: LayoutItem[]; presets?: string[]; preset?: string }
interface SearchHit { id: string; title: string; subtitle: string; icon?: string; iconTile?: [string, string]; picture?: string }
/** What a color means, everywhere: green is done or on, red failed, amber is now, blue is only a note. */
type Tone = 'ok' | 'er' | 'am' | 'no';
type View = 'deck' | 'mixer' | 'search' | 'macs';

/** The Mac's own deck window opens this page with #mac: it has no Macs tab and never asks for a pairing code. */
const IN_MAC_WINDOW = /(^#|&)mac(&|$)/.test(location.hash);

const KEYS = { token: 'sf.token', device: 'sf.deviceName', awake: 'sf.awake', haptic: 'sf.haptic', left: 'sf.left', deck: 'sf.deck' };

const state = {
  token: localStorage.getItem(KEYS.token),
  snapshot: null as Snapshot | null,
  connected: false,
  view: 'deck' as View,
  deckID: localStorage.getItem(KEYS.deck),
  bank: 0,
  results: [] as SearchHit[],
  query: '',
  toast: '' as string,
  toastKind: 'ok' as Tone,
  /** On its way out. */
  toastLeaving: false,
  pairError: '',
  pairing: false,
  roomMenu: false,
  moreDecks: false,
  scanning: false,
  flashes: new Map<string, string>(),
  /** Commands started from search that haven't ended yet, by their flash key. */
  running: new Set<string>(),
  /** When each key was last pressed and last flashed, and the toast came: a redraw picks its animation up where it was. */
  since: new Map<string, number>(),
  /** A fader being dragged: snapshots wait until it's let go, so the drag isn't redrawn away. */
  dragging: false,
  heldSnapshot: null as Snapshot | null,
  /** Something asked to redraw during a fader drag; it happens when the finger lifts. */
  renderPending: false,
  faders: new Map<string, number>(),
  /** XY pads being moved here, so a snapshot doesn't pull the point back mid-move. */
  xy: new Map<string, [number, number]>(),
  /** What's typed in each text field and not yet sent, so a redraw keeps it. */
  texts: new Map<string, string>(),
  settings: {
    awake: localStorage.getItem(KEYS.awake) !== 'false',
    haptic: localStorage.getItem(KEYS.haptic) !== 'false',
    left: localStorage.getItem(KEYS.left) === 'true',
  },
};

let socket: WebSocket | null = null;
let retry = 0;
let toastTimer = 0;
let wakeLock: { release(): Promise<void> } | null = null;

// MARK: DOM helper

type Child = Node | string | null | undefined | false;
function h<K extends keyof HTMLElementTagNameMap>(tag: K, attrs: Record<string, unknown> = {}, ...children: Child[]): HTMLElementTagNameMap[K] {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (v === undefined || v === null || v === false) continue;
    if (k.startsWith('on') && typeof v === 'function') el.addEventListener(k.slice(2).toLowerCase(), v as EventListener);
    else if (k === 'style' && typeof v === 'object') Object.assign(el.style, v);
    else if (k === 'class') el.className = String(v);
    else if (k in el && typeof v !== 'string') (el as unknown as Record<string, unknown>)[k] = v;
    else el.setAttribute(k, v === true ? '' : String(v));
  }
  for (const c of children) if (c !== null && c !== undefined && c !== false) el.append(typeof c === 'string' ? document.createTextNode(c) : c);
  return el;
}

function svg(path: string, size = 22): SVGSVGElement {
  const ns = 'http://www.w3.org/2000/svg';
  const s = document.createElementNS(ns, 'svg');
  s.setAttribute('width', String(size)); s.setAttribute('height', String(size)); s.setAttribute('viewBox', '0 0 24 24');
  s.setAttribute('fill', 'currentColor'); s.setAttribute('aria-hidden', 'true');
  s.innerHTML = path; // constant icon paths only
  return s;
}

/** Solid shapes, so they read at a glance. `line` ones are drawn with a round pen. */
const line = (d: string) => `<path d="${d}" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/>`;
const ICONS = {
  rtz: '<rect x="4" y="5" width="3.4" height="14" rx="1.4"/><path d="M20 6.6v10.8a1.3 1.3 0 0 1-2 1.1l-8.2-5.4a1.3 1.3 0 0 1 0-2.2L18 5.5a1.3 1.3 0 0 1 2 1.1z"/>',
  play: '<path d="M7 5.7v12.6a1.5 1.5 0 0 0 2.3 1.3l9.9-6.3a1.5 1.5 0 0 0 0-2.6L9.3 4.4A1.5 1.5 0 0 0 7 5.7z"/>',
  stop: '<rect x="5.5" y="5.5" width="13" height="13" rx="2.5"/>',
  record: '<circle cx="12" cy="12" r="7"/>',
  chevron: line('M6 9l6 6 6-6'), back: line('M15 5l-7 7 7 7'), next: line('M9 5l7 7-7 7'),
  check: line('M5 13l5 5L19 7'), cross: line('M6 6l12 12M18 6L6 18'), note: line('M12 11v7') + '<circle cx="12" cy="6" r="2"/>',
  grid: [4, 10, 16].flatMap((x) => [7, 13].map((y) => `<rect x="${x - 0.5}" y="${y - 0.5}" width="5" height="5" rx="1.2"/>`)).join(''),
  sliders: '<rect x="4.7" y="4" width="2" height="16" rx="1"/><rect x="11" y="4" width="2" height="16" rx="1"/><rect x="17.3" y="4" width="2" height="16" rx="1"/><circle cx="5.7" cy="14.5" r="2.9"/><circle cx="12" cy="8.5" r="2.9"/><circle cx="18.3" cy="13" r="2.9"/>',
  qr: '<path fill-rule="evenodd" d="M4 4h7v7H4zM6 6v3h3V6zM13 4h7v7h-7zM15 6v3h3V6zM4 13h7v7H4zM6 15v3h3v-3zM13 13h3v3h-3zM17 17h3v3h-3zM17 13h3v2h-3zM13 17.5h2.5V20H13z"/>',
  sun: '<circle cx="12" cy="12" r="4.5"/>' + line('M12 2.6v1M12 20.4v1M2.6 12h1M20.4 12h1M5.4 5.4l.7.7M17.9 17.9l.7.7M5.4 18.6l.7-.7M17.9 6.1l.7-.7'),
  buzz: '<rect x="8" y="4" width="8" height="16" rx="2"/>' + line('M4 9v6M20 9v6'),
  left: line('M11 6l-6 6 6 6M5 12h14'),
};
type IconName = keyof typeof ICONS;

/** The two colors of a tile, top and bottom, as the Mac's SymbolHue has them. */
const HUES = { red: ['#FF6B6B', '#CF2438'], green: ['#4CC764', '#188038'], amber: ['#F5B32E', '#C97700'], teal: ['#2FC4B2', '#0A7F78'],
  blue: ['#4FA5FF', '#1560CC'], purple: ['#AC82FF', '#6638D6'], slate: ['#8497A8', '#4D5E6E'] } as const;

/** One of the page's own icons on a color tile, like the Mac's symbols on theirs. */
function tileOf(name: IconName, hue: keyof typeof HUES, size = 20): HTMLElement {
  return h('span', { class: 'tile mini', 'aria-hidden': 'true', style: { width: `${size}px`, height: `${size}px`, backgroundImage: `linear-gradient(${HUES[hue].join(', ')})` } },
    svg(ICONS[name], size * 0.68));
}

/** The app's color icons, the same ones as on the Mac (third_party/art). They name places and things. */
const ART = ['antenna', 'decks', 'fader', 'gear', 'laptop', 'lock', 'phone', 'search'] as const;
function art(name: typeof ART[number], size: number): HTMLElement {
  return h('img', { class: 'art', src: `art/${name}.png`, alt: '', draggable: 'false', style: { width: `${size}px`, height: `${size}px` } });
}
/** Fetched at the start, so they're here when the Mac isn't, such as on the screen that says so. */
const artReady = ART.map((name) => { const i = new Image(); i.src = `art/${name}.png`; return i; });

/** A screen with nothing on it yet: a large icon in its own light, what it is, and what to do. */
function emptyState(name: typeof ART[number], title: string, text: string, ...more: Child[]): HTMLElement {
  return h('div', { class: 'k empty-state' }, h('div', { class: `hero ${name}` }, art(name, 84)), h('h2', {}, title), h('p', { class: 's' }, text), ...more);
}

// MARK: Connection

function wsURL(): string {
  const proto = location.protocol === 'https:' ? 'wss:' : 'ws:';
  return `${proto}//${location.host}/ws`;
}

function connect(): void {
  if (!state.token) return;
  socket?.close();
  const ws = new WebSocket(wsURL());
  socket = ws;
  ws.onopen = () => { ws.send(JSON.stringify({ type: 'hello', token: state.token })); };
  ws.onmessage = (e) => onMessage(JSON.parse(String(e.data)));
  ws.onclose = () => {
    if (socket !== ws) return;
    if (state.connected) say('The Mac went offline.');
    state.connected = false; state.running.clear(); render();
    if (state.token) setTimeout(connect, Math.min(10000, 500 * 2 ** retry++));
  };
}

/** The Mac has let this phone in, and can still be reached. */
const live = (): boolean => state.connected && socket?.readyState === WebSocket.OPEN;

/** Sends now, or says it couldn't: the key that asked, if there is one, shakes. */
function send(msg: Record<string, unknown>, key?: string): void {
  if (live()) { socket!.send(JSON.stringify(msg)); return; }
  if (key) flash(key, 'flash-er');
  // Short, since the bar's mark says it too.
  toast('Not connected to the Mac yet.', 'er', 3000);
}

function onMessage(m: Record<string, any>): void {
  switch (m.type) {
    case 'welcome':
      if (!state.connected) say('Connected to the Mac.');
      state.connected = true; retry = 0;
      setSnapshot(m.snapshot);
      break;
    case 'snapshot':
      setSnapshot(m.snapshot);
      break;
    case 'runStarted':
      break;
    case 'runFinished':
      if (m.status === 'failed') toast(`${m.name}: ${m.message ?? 'stopped'}`, 'er');
      ended(m);
      break;
    case 'showDeck':
      // A Show deck step on the Mac: a deck, or "surface:" and a designed surface. Only ones this phone knows about.
      // With follow, the Mac's front app changed: a phone on a deck tab switches, one on a designed surface stays.
      if (m.follow && (state.deckID?.startsWith(SURFACE) || state.view !== 'deck' || state.dragging)) break;
      if (state.snapshot?.decks.some((d) => d.id === m.deckID) || state.snapshot?.surfaces?.some((s) => SURFACE + s.id === m.deckID)) {
        state.view = 'deck'; selectDeck(m.deckID);
      }
      break;
    case 'searchResults':
      if (m.query === state.query) {
        state.results = m.results;
        for (const r of state.results) if (r.icon) hitIcons.set(r.icon, r);
        renderResults();
      }
      break;
    case 'error':
      if (m.code === 'unpaired') { forget(); state.pairError = m.message; render(); }
      else { state.running.clear(); toast(m.message, 'er'); }
      break;
  }
}

function setSnapshot(s: Snapshot | undefined): void {
  if (!s) return;
  if (state.dragging || Date.now() < settling) { state.heldSnapshot = s; return; }
  state.snapshot = s;
  applyTheme(s.theme);
  const decks = s.decks;
  const known = decks.some((d) => d.id === state.deckID) || (s.surfaces ?? []).some((v) => SURFACE + v.id === state.deckID);
  if (!state.deckID || !known) state.deckID = s.activeDeckID ?? decks.find((d) => !d.parentID)?.id ?? (s.surfaces?.[0] ? SURFACE + s.surfaces[0].id : null);
  render();
}

/** A run ended: a check or a cross on whatever started it, a key, a list's row, a Go, a transport key or a search result. */
function ended(m: Record<string, any>): void {
  const failed = m.status === 'failed';
  const key = m.transport !== undefined ? `transport:${m.transport}` : m.commandID !== undefined ? `command:${m.commandID}`
    : m.surfaceID !== undefined && m.itemID !== undefined ? `${SURFACE}${m.surfaceID}:${m.itemID}${m.row !== undefined ? `:${m.row}` : ''}`
    : m.deckID !== undefined && m.position !== undefined ? `${m.deckID}:${m.position}` : '';
  if (!key) return;
  // The message says a failure aloud.
  if (!failed) say(`${m.name}: done.`);
  flash(key, failed ? 'flash-er' : 'flash-ok');
}

function applyTheme(t: Record<string, string> | undefined): void {
  if (!t) return;
  const map: Record<string, string> = { background: '--bg', surface: '--surface', sidebar: '--sidebar', border: '--border', text: '--text',
    textMuted: '--muted', accent: '--accent', onAccent: '--on-accent', success: '--ok', error: '--error', info: '--info', radius: '--radius' };
  for (const [k, v] of Object.entries(t)) if (map[k] && /^[#0-9a-zA-Z(),.% ]+$/.test(v)) document.documentElement.style.setProperty(map[k], v);
}

function forget(): void {
  state.token = null; localStorage.removeItem(KEYS.token); state.snapshot = null; state.connected = false; socket?.close(); socket = null;
}

async function pair(code: string): Promise<void> {
  const digits = code.replace(/\D/g, '');
  if (digits.length !== 6) { state.pairError = 'Pairing codes have 6 digits.'; render(); return; }
  state.pairing = true; state.pairError = ''; render();
  try {
    const name = localStorage.getItem(KEYS.device) ?? guessDeviceName();
    const r = await fetch('/api/pair', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ code: digits, name }) });
    const body = await r.json();
    if (!r.ok) throw new Error(body.error ?? 'Pairing failed.');
    state.token = body.token; localStorage.setItem(KEYS.token, body.token);
    history.replaceState(null, '', location.pathname);
    state.view = 'deck';
    connect();
  } catch (e) {
    state.pairError = e instanceof Error ? e.message : 'Pairing failed.';
  } finally {
    state.pairing = false; render();
  }
}

function guessDeviceName(): string {
  const ua = navigator.userAgent;
  if (/iPad/.test(ua) || (/Macintosh/.test(ua) && 'ontouchend' in document)) return 'iPad';
  if (/iPhone/.test(ua)) return 'iPhone';
  if (/Android/.test(ua)) return /Mobile/.test(ua) ? 'Android phone' : 'Android tablet';
  return 'Browser';
}

// MARK: Feedback

function tap(): void { if (state.settings.haptic && 'vibrate' in navigator) navigator.vibrate(10); }

function toast(text: string, kind: Tone, ms = kind === 'er' ? 5000 : 2800): void {
  // The same message again only nudges the one that's up.
  const again = state.toast === text && !state.toastLeaving;
  state.toast = text; state.toastKind = kind; state.toastLeaving = false; state.since.set('toast', Date.now());
  say(text, kind === 'er'); render();
  if (again) document.querySelector('.toast')?.classList.add('again');
  clearTimeout(toastTimer);
  toastTimer = window.setTimeout(dismissToast, ms);
}

function dismissToast(): void {
  if (!state.toast || state.toastLeaving) return;
  clearTimeout(toastTimer);
  state.toastLeaving = true; state.since.set('toast', Date.now()); render();
  toastTimer = window.setTimeout(() => { state.toast = ''; state.toastLeaving = false; render(); }, 240);
}

/** For screen readers only. The page redraws often, so they listen to one line that says what changed, not to the page. */
function say(text: string, urgent = false): void {
  const el = document.getElementById(urgent ? 'say-now' : 'say');
  if (!el) return;
  el.textContent = ''; window.setTimeout(() => { el.textContent = text; }, 50);
}

function flash(key: string, cls: string): void {
  const now = Date.now();
  state.running.delete(key);
  state.flashes.set(key, cls); state.since.set(`flash ${key}`, now); render();
  // A failure stays a little longer. A newer flash on the same key has its own end.
  setTimeout(() => { if (state.since.get(`flash ${key}`) === now) { state.flashes.delete(key); render(); } }, cls === 'flash-er' ? 1500 : 950);
}

/** Everything that can be pressed dips and springs back, and goes on doing so when an answer redraws the page. */
const PRESSABLE = 'button, .tick';
/** The same button after a redraw: by its ID, or by where it is and what it says. */
function nameOf(el: Element): string {
  return el.id || `${el.closest('nav, [role=tablist], [role=radiogroup], main, section, header')?.className ?? ''}/${el.getAttribute('aria-label') ?? el.textContent}`;
}
const tapped = new Map<string, number>();
document.addEventListener('click', (e) => {
  const el = (e.target as Element | null)?.closest<HTMLElement>(PRESSABLE);
  if (!el || (el as HTMLButtonElement).disabled) return;
  tap();
  tapped.set(nameOf(el), Date.now());
  el.style.setProperty('--tap', '0ms');
  el.classList.remove('tapped'); void el.offsetWidth; el.classList.add('tapped');
}, true);

function keepTapping(root: HTMLElement): void {
  const now = Date.now();
  for (const [name, at] of tapped) if (now - at > 450) tapped.delete(name);
  if (!tapped.size) return;
  for (const el of root.querySelectorAll<HTMLElement>(PRESSABLE)) {
    const at = tapped.get(nameOf(el));
    if (at !== undefined) { el.classList.add('tapped'); el.style.setProperty('--tap', `-${now - at}ms`); }
  }
}

/** Something that has just come on screen springs in, and a redraw picks it up where it was. */
function entering<T extends HTMLElement>(el: T, what: string): T {
  const ago = Date.now() - (state.since.get(`enter ${what}`) ?? 0);
  if (ago < 420) { el.classList.add('entering'); el.style.setProperty('--enter', `-${ago}ms`); }
  return el;
}
const enter = (what: string): void => { state.since.set(`enter ${what}`, Date.now()); };

function show(view: View): void {
  if (state.view !== view) enter('screen');
  state.view = view; state.roomMenu = false; render();
}

/** Classes and start times for what a key is doing: running, or just ended (styles.css, "How keys move"). */
function motion<T extends HTMLElement>(el: T, key: string, running = false): T {
  const now = Date.now();
  const ago = (what: string) => now - (state.since.get(`${what} ${key}`) ?? 0);
  if (state.flashes.has(key)) el.classList.add(state.flashes.get(key)!);
  if (running) { el.classList.add('running'); el.style.setProperty('--turn', `-${now % 1200}ms`); }
  if (state.flashes.has(key)) el.style.setProperty('--mark', `-${ago('flash')}ms`);
  return el;
}

async function updateWakeLock(): Promise<void> {
  const nav = navigator as Navigator & { wakeLock?: { request(type: 'screen'): Promise<{ release(): Promise<void> }> } };
  if (state.settings.awake && document.visibilityState === 'visible' && nav.wakeLock && !wakeLock) {
    try { wakeLock = await nav.wakeLock.request('screen'); } catch { /* not allowed right now */ }
  } else if (!state.settings.awake && wakeLock) {
    await wakeLock.release(); wakeLock = null;
  }
}

// MARK: Views

function render(): void {
  // Redrawing would replace the fader under the finger and drop the drag, so wait until it lifts.
  if (state.dragging) { state.renderPending = true; return; }
  state.renderPending = false;
  const root = document.getElementById('app')!;
  root.classList.toggle('left-handed', state.settings.left);
  // Out of reach, the keys stay up but dim.
  root.classList.toggle('away', !state.connected);
  const active = document.activeElement as HTMLInputElement | null;
  // A redraw replaces what has the focus, which a keyboard and a screen reader would otherwise lose.
  const focused = active && root.contains(active) ? nameOf(active) : '';
  const scrolled = root.querySelector('.tabs')?.scrollLeft;
  // A redraw replaces the text box being typed in; put the caret back where it was.
  const caret = active instanceof HTMLInputElement ? [active.selectionStart, active.selectionEnd] : null;
  root.replaceChildren(...(state.token && state.view !== 'macs' ? appView() : [pairView()]), ...(state.token ? [bottomNav()] : [pairNavPlaceholder()]));
  if (state.toast) root.append(h('div', { class: `c toast f${state.toastLeaving ? ' leaving' : ''}`, onclick: dismissToast, style: { animationDelay: `-${Date.now() - (state.since.get('toast') ?? 0)}ms` } },
    markOf(state.toastKind), h('span', { class: 'g' }, state.toast)));
  keepTapping(root);
  const tabs = root.querySelector<HTMLElement>('.tabs');
  if (tabs) showTab(tabs, scrolled);
  // Scale a designed surface now it's on the page, so it never shows a frame at full size.
  fitLayout();
  if (focused) {
    const el = document.getElementById(focused) ?? [...root.querySelectorAll<HTMLElement>(PRESSABLE)].find((x) => nameOf(x) === focused);
    el?.focus({ preventScroll: true });
    if (caret && el instanceof HTMLInputElement && caret[0] !== null) el.setSelectionRange(caret[0], caret[1]);
  }
}

/** The tabs stay where they were scrolled to, and glide to the open one when it changes. */
let shownTab = '';
function showTab(tabs: HTMLElement, was: number | undefined): void {
  tabs.scrollLeft = was ?? 0;
  const now = `${state.deckID}`, el = tabs.querySelector<HTMLElement>('.sel');
  if (!el || (now === shownTab && was !== undefined)) return;
  const calm = !shownTab || was === undefined || matchMedia('(prefers-reduced-motion: reduce)').matches;
  shownTab = now;
  tabs.scrollTo({ left: el.offsetLeft - (tabs.clientWidth - el.offsetWidth) / 2, behavior: calm ? 'auto' : 'smooth' });
}

/** A round mark: a green check, a red cross, an amber triangle for now, a blue note. The shape says it without the color. */
function markOf(tone: Tone): HTMLElement {
  return h('span', { class: `mark ${tone}`, 'aria-hidden': 'true' }, svg(ICONS[({ ok: 'check', er: 'cross', am: 'play', no: 'note' } as const)[tone]], 15));
}

function pairNavPlaceholder(): HTMLElement { return h('div'); }

function appView(): HTMLElement[] {
  if (!state.snapshot) {
    return [emptyState('antenna', state.connected ? 'Loading…' : 'Connecting to the Mac…', 'Make sure the Mac is awake and on the same Wi-Fi.')];
  }
  switch (state.view) {
    case 'mixer': return mixerView();
    case 'search': return searchView();
    default: return deckView();
  }
}

function roomHeader(right: HTMLElement): HTMLElement {
  const s = state.snapshot!;
  const room = s.room ?? s.macName;
  const toggleMenu = (on: boolean) => { state.roomMenu = on; enter('menu'); render(); document.getElementById(on ? 'switch-room' : 'room')?.focus(); };
  const header = h('header', { class: 'top f' },
    h('button', { id: 'room', class: `b room${state.roomMenu ? ' open' : ''}`, type: 'button', 'aria-expanded': String(state.roomMenu), 'aria-controls': 'room-menu', onclick: () => toggleMenu(!state.roomMenu) },
      art('laptop', 22), room, svg(ICONS.chevron, 14)),
    h('span', { class: 'g' }), right);
  if (!state.roomMenu) return header;
  return h('div', { style: { position: 'relative' }, onkeydown: (e: Event) => { if ((e as KeyboardEvent).key === 'Escape') toggleMenu(false); } }, header,
    h('div', { class: 'shade', onclick: () => toggleMenu(false) }),
    entering(h('div', { class: 'c k menu', id: 'room-menu', role: 'group', 'aria-label': 'This Mac' },
      h('div', { class: 'f' }, art('laptop', 34), h('div', {}, h('div', { style: { fontWeight: '600' } }, s.macName), h('div', { class: 'm' }, 'This Mac'))),
      h('button', { id: 'switch-room', class: 'b', type: 'button', onclick: () => show('macs') }, 'Switch room', svg(ICONS.next, 14))), 'menu'));
}

/** Connected, trying, or gone: three colors and three shapes. */
function statusTag(): HTMLElement {
  if (state.connected) return h('span', { class: 't ok' }, svg(ICONS.check, 12), 'Connected');
  return retry < 3 ? h('span', { class: 't am trying' }, h('i', {}), 'Connecting') : h('span', { class: 't er' }, svg(ICONS.cross, 12), 'Offline');
}

const SURFACE = 'surface:';

function deckView(): HTMLElement[] {
  const s = state.snapshot!;
  const allTop = s.decks.filter((d) => !d.parentID);
  const surfaces = s.surfaces ?? [];
  const layout = surfaces.find((v) => SURFACE + v.id === state.deckID);
  const { tabs: topDecks, more } = splitDecks(allTop, s.workingApp, state.deckID ?? undefined);
  const deck = layout ? undefined : s.decks.find((d) => d.id === state.deckID) ?? topDecks[0];
  const out: HTMLElement[] = [roomHeader(statusTag())];
  if (layout) {
    out.push(tabBar(topDecks, surfaces, undefined, layout, more));
    if (state.moreDecks && more.length) out.push(entering(moreDecksPanel(more), 'more'));
    const presets = presetBar(layout);
    if (presets) out.push(presets);
    out.push(entering(layoutView(layout), 'deck'));
    return out;
  }
  if (!deck) {
    out.push(emptyState('decks', 'No decks yet', 'Make a deck on the Mac and it shows up here.'));
    return out;
  }
  out.push(tabBar(topDecks, surfaces, deck, undefined, more));
  if (state.moreDecks && more.length && !deck.parentID) out.push(entering(moreDecksPanel(more), 'more'));

  const grid = h('main', { class: 'grid', style: { gridTemplateColumns: `repeat(${deck.columns}, minmax(0, 1fr))`, gridTemplateRows: `repeat(${deck.rows}, minmax(0, 1fr))` } });
  for (let i = 0; i < deck.rows * deck.columns; i++) {
    const b = deck.buttons.find((x) => x.position === i);
    if (!b) { grid.append(h('div', { class: 'b empty', 'aria-hidden': 'true' })); continue; }
    const key = `${deck.id}:${i}`;
    // Told by command ID on the Mac, so two keys that share a label don't both light.
    const isRunning = b.running === true;
    const btn = h('button', {
      id: `key-${key}`, class: `b${b.failed ? ' failed' : ''}`, type: 'button', 'aria-pressed': b.active && !isRunning ? 'true' : undefined,
      'aria-description': isRunning ? 'Running' : b.failed ? 'Failed just now' : b.opensDeck ? 'Opens a deck' : undefined,
      style: { backgroundColor: b.color ?? '', borderColor: b.failed ? 'var(--error)' : b.active && !isRunning ? 'var(--ok)' : (b.color ?? ''), color: b.textColor ?? (b.active && !isRunning && !b.color ? 'var(--ok)' : '') },
      onclick: () => {
        if (b.opensDeck) { selectDeck(b.opensDeck); return; }
        send({ type: 'press', deckID: deck.id, position: i }, key);
      },
    }, iconFor(b.icon, !b.color), b.label, b.opensDeck ? h('span', { class: 'opens', 'aria-hidden': 'true' }, svg(ICONS.next, 13)) : null);
    grid.append(motion(btn, key, isRunning));
  }
  out.push(entering(grid, 'deck'));

  if (s.transport) {
    // The same tiles these symbols have on keys: green to play, red to stop or record.
    const t = (action: 'rtz' | 'play' | 'stop' | 'record', hue: keyof typeof HUES, label: string) =>
      motion(h('button', { id: `transport-${action}`, class: 'b g', type: 'button', 'aria-label': label, onclick: () => send({ type: 'transport', action }, `transport:${action}`) },
        tileOf(action, hue, 32)), `transport:${action}`);
    out.push(h('div', { class: 'f transport', role: 'group', 'aria-label': 'Transport' },
      t('rtz', 'green', 'Return to start'), t('play', 'green', 'Play'), t('stop', 'red', 'Stop'), t('record', 'red', 'Record')));
  }
  return out;
}

/** With a working app that has decks, its decks, decks for any app and the deck on screen are tabs; the rest wait
 *  under More decks. Without one, every deck is a tab. */
function splitDecks(top: DeckView[], workingApp: string | undefined, selectedID: string | undefined): { tabs: DeckView[]; more: DeckView[] } {
  if (!workingApp || !top.some((d) => d.app === workingApp)) return { tabs: top, more: [] };
  const tabs = top.filter((d) => !d.app || d.app === workingApp || d.id === selectedID);
  return { tabs, more: top.filter((d) => !tabs.includes(d)) };
}

/** The other apps' decks, under each app's name. */
function moreDecksPanel(more: DeckView[]): HTMLElement {
  const groups = new Map<string, DeckView[]>();
  for (const d of more) {
    const name = d.appName ?? d.app ?? 'Other';
    groups.set(name, [...(groups.get(name) ?? []), d]);
  }
  const panel = h('section', { class: 'k more-decks', id: 'more-decks', 'aria-label': 'More decks' });
  for (const [name, decks] of groups) {
    panel.append(h('div', { class: 'm' }, name));
    const row = h('div', { class: 'w' });
    for (const d of decks) row.append(h('button', { class: 'b', type: 'button', onclick: () => { state.moreDecks = false; selectDeck(d.id); } }, tileOf('grid', 'slate'), d.name));
    panel.append(row);
  }
  return panel;
}

function tabBar(topDecks: DeckView[], surfaces: SurfaceView[], deck: DeckView | undefined, layout: SurfaceView | undefined, more: DeckView[] = []): HTMLElement {
  const tabs = h('div', { class: 'f tabs', role: 'tablist', 'aria-label': 'Decks and surfaces' });
  if (deck?.parentID) {
    tabs.append(h('button', { class: 'b', type: 'button', 'aria-label': `Back to ${state.snapshot?.decks.find((d) => d.id === deck.parentID)?.name ?? 'the deck before'}`,
      onclick: () => selectDeck(deck.parentID!, true) }, svg(ICONS.back, 16), 'Back'));
  }
  const tab = (id: string, name: string, on: boolean, cls = '') =>
    tabs.append(h('button', { class: `b${on ? ' sel' : ''}${cls}`, type: 'button', role: 'tab', 'aria-selected': String(on), onclick: () => selectDeck(id) },
      cls ? tileOf('sliders', 'blue') : tileOf('grid', 'slate'), name));
  for (const d of deck?.parentID ? [deck] : topDecks) tab(d.id, d.name, d.id === deck?.id);
  if (!deck?.parentID) for (const v of surfaces) tab(SURFACE + v.id, v.name, v.id === layout?.id, ' layout-tab');
  if (!deck?.parentID && more.length) {
    tabs.append(h('button', {
      class: `b more-tab${state.moreDecks ? ' sel' : ''}`, type: 'button', 'aria-expanded': String(state.moreDecks), 'aria-controls': 'more-decks',
      onclick: () => { state.moreDecks = !state.moreDecks; enter('more'); render(); },
    }, `More decks (${more.length})`, svg(ICONS.chevron, 13)));
  }
  return tabs;
}

/** A surface's presets, such as Insert A to E: choosing one changes what its keys act on, on every phone. */
function presetBar(v: SurfaceView): HTMLElement | null {
  if (!v.presets?.length) return null;
  return h('div', { class: 'f presets', role: 'radiogroup', 'aria-label': `${v.name}: preset` },
    ...v.presets.map((name) => h('button', {
      class: `b${name === v.preset ? ' sel' : ''}`, type: 'button', role: 'radio', 'aria-checked': String(name === v.preset),
      onclick: () => {
        if (name === v.preset) return;
        send({ type: 'preset', surfaceID: v.id, name });
        // Chosen here at once; the Mac's next word settles it.
        if (state.connected) { v.preset = name; render(); }
      },
    }, name)));
}

/** A designed surface: items placed in points of the designer's screen, scaled to fit this one. */
function layoutView(v: SurfaceView): HTMLElement {
  const canvas = h('div', { class: 'canvas', style: { width: `${v.width}px`, height: `${v.height}px` } });
  for (const it of v.items) canvas.append(layoutItem(v, it));
  const main = h('main', { class: 'layout', 'aria-label': v.name }, canvas);
  requestAnimationFrame(() => fitLayout(main));
  return main;
}

function fitLayout(main: HTMLElement | null = document.querySelector('main.layout')): void {
  const canvas = main?.firstElementChild as HTMLElement | null;
  if (!main || !canvas) return;
  const w = parseFloat(canvas.style.width), hgt = parseFloat(canvas.style.height);
  const k = Math.min(main.clientWidth / w, main.clientHeight / hgt);
  canvas.style.transform = `scale(${k > 0 && isFinite(k) ? k : 1})`;
  canvas.style.left = `${Math.max(0, (main.clientWidth - w * k) / 2)}px`;
}

function layoutItem(v: SurfaceView, it: LayoutItem): HTMLElement {
  const place = { left: `${it.x}px`, top: `${it.y}px`, width: `${it.width}px`, height: `${it.height}px` };
  switch (it.kind) {
    case 'group':
      return h('section', { class: 'li group', 'aria-label': it.label || 'Group', style: { ...place, borderColor: it.color ?? '' } },
        it.label ? h('div', { class: 'm', style: { color: it.textColor ?? '' } }, it.label) : null);
    case 'label':
      return h('div', { class: 'li label', style: { ...place, color: it.textColor ?? '', background: it.color ?? '' } }, it.label);
    case 'fader':
      return faderView(v, it, place);
    case 'xyPad':
      return xyView(v, it, place);
    case 'textField':
      return textFieldView(v, it, place);
    case 'list':
      return listView(v, it, place);
    case 'image':
      // A picture from the Mac (a library image or an SF Symbol). Its label, if any, is what a screen reader hears.
      return h('div', { class: 'li image', role: it.label ? 'img' : undefined, 'aria-label': it.label || undefined, 'aria-hidden': it.label ? undefined : 'true',
        style: { ...place, color: it.textColor ?? '', background: it.color ?? '' } }, iconFor(it.icon));
    default: {
      const itemKey = `${SURFACE}${v.id}:${it.id}`, on = it.active === true && !it.running;
      const fit = keyFit(it.label, Boolean(it.icon), it.width, it.height);
      const key: HTMLButtonElement = h('button', {
        id: `key-${v.id}:${it.id}`, class: `b li key${it.failed ? ' failed' : ''}${fit.cls}`, type: 'button', 'aria-pressed': on ? 'true' : undefined,
        'aria-description': it.running ? 'Running' : it.failed ? 'Failed just now' : it.opens ? 'Opens a deck' : undefined,
        style: { ...place, fontSize: fit.size, backgroundColor: it.color ?? '', borderColor: it.failed ? 'var(--error)' : on ? 'var(--ok)' : (it.color ?? ''), color: it.textColor ?? (on && !it.color ? 'var(--ok)' : '') },
        onclick: () => { if (it.opens) selectDeck(it.opens); else send({ type: 'pressItem', surfaceID: v.id, itemID: it.id }, itemKey); },
      }, iconFor(fit.icon ? it.icon : undefined, !it.color), it.label, it.opens ? h('span', { class: 'opens', 'aria-hidden': 'true' }, svg(ICONS.next, 13)) : null);
      return motion(key, itemKey, it.running === true);
    }
  }
}

/** How a key's label and icon fit it. The font shrinks when the longest word is wider than the key, so "Metronome"
 * isn't split over two lines; measured in the page's own font, down to 11 points, past which the word breaks. */
let measurer: CanvasRenderingContext2D | null = null;
function keyFit(label: string | undefined, icon: boolean, width: number, height: number): { size: string; cls: string; icon: boolean } {
  const words = (label ?? '').split(/\s+/).filter(Boolean);
  measurer ??= document.createElement('canvas').getContext('2d');
  if (!words.length || !measurer) return { size: '', cls: '', icon };
  measurer.font = `600 15px ${getComputedStyle(document.querySelector(".r") ?? document.body).fontFamily}`;
  const wide = (t: string) => measurer!.measureText(t).width;
  const widest = Math.max(...words.map(wide));
  const fit = (room: number) => widest <= room ? 15 : Math.floor((15 * room / widest) * 2) / 2;
  const px = (size: number) => size === 15 ? '' : `${Math.max(11, size)}px`;
  const room = width - 14; // 6 points of padding and a 1-point border each side
  if (!icon || height >= 80) return { size: px(fit(room)), cls: '', icon };
  // A short key has no room for the usual icon over its label.
  const size = Math.min(13, Math.max(11, fit(room)));
  let lines = 1, line = '';
  for (const w of words) {
    const next = line ? `${line} ${w}` : w;
    if (line && wide(next) * size / 15 > room) { lines++; line = w; } else line = next;
  }
  const over = 24 + 3 + lines * size * 1.1 <= height - 10; // a smaller icon over it, with 4 points of padding
  if (over) return { size: `${size}px`, cls: ' short stack', icon };
  // Lower still, it sits beside the label: a 26-point tile and a 7-point gap. With room for neither, the label alone.
  const beside = fit(room - 33);
  return beside >= 11 ? { size: px(beside), cls: ' short', icon } : { size: `${size}px`, cls: '', icon: false };
}

/** Where each list was scrolled to, so a new snapshot redrawing it doesn't jump back to the top. */
const listScroll = new Map<string, number>();

/** A list: a row for each item of a list in the Mac's live state, such as the session's markers, that scrolls.
 * Tapping a row runs the list's command with that row; the selected row is lit, as on a deck. */
function listView(v: SurfaceView, it: LayoutItem, place: Record<string, string>): HTMLElement {
  const key = `${v.id}:${it.id}`, rows = it.rows ?? [];
  const box = h('div', {
    id: `list-${key}`, class: 'li list', role: 'group', 'aria-label': it.label || 'List',
    style: { ...place, background: it.color ?? '', color: it.textColor ?? '' },
    onscroll: () => listScroll.set(key, box.scrollTop),
  }, ...(rows.length ? rows.map((r, i) => motion(h('button', {
    id: `row-${key}:${i}`, class: `b row${r.selected ? ' on' : ''}`, type: 'button', 'aria-current': r.selected ? 'true' : undefined,
    onclick: () => send({ type: 'row', surfaceID: v.id, itemID: it.id, row: i }, `${SURFACE}${key}:${i}`),
  }, iconFor(it.icon, true), h('span', { class: 'rt' }, r.title)), `${SURFACE}${key}:${i}`)) : [h('div', { class: 'm empty' }, it.label || 'Nothing listed yet')]));
  const was = listScroll.get(key);
  if (was) requestAnimationFrame(() => { box.scrollTop = was; });
  return box;
}

/** A text field: type, then Go (or Return) sends the text, and the Mac runs the field's command with it. */
function textFieldView(v: SurfaceView, it: LayoutItem, place: Record<string, string>): HTMLElement {
  const key = `${v.id}:${it.id}`;
  const kb = it.keyboard ?? 'text';
  const input = h('input', {
    id: `text-${key}`, type: 'text', enterkeyhint: 'go', autocomplete: 'off', autocapitalize: kb === 'text' ? 'sentences' : 'off', spellcheck: 'false',
    inputmode: kb === 'text' ? 'text' : kb === 'number' ? 'numeric' : 'decimal', maxlength: '200',
    placeholder: kb === 'timecode' ? '00:00:00:00' : kb === 'number' ? '123' : '', 'aria-label': it.label || 'Text',
  }) as HTMLInputElement;
  input.value = state.texts.get(key) ?? '';
  input.addEventListener('input', () => {
    // Timecode: digits only, with colons put in as you type.
    if (kb === 'timecode') {
      const d = input.value.replace(/\D/g, '').slice(0, 8);
      input.value = d.replace(/(\d{2})(?=\d)/g, '$1:');
    } else if (kb === 'number') {
      input.value = input.value.replace(/[^\d.\-]/g, '');
    }
    state.texts.set(key, input.value);
  });
  const go = () => {
    const text = input.value.trim();
    // Nothing to send yet: the box asks for it.
    if (!text) { input.focus(); input.classList.remove('asking'); void input.offsetWidth; input.classList.add('asking'); return; }
    const connected = live();
    send({ type: 'text', surfaceID: v.id, itemID: it.id, text }, `${SURFACE}${key}`);
    if (!connected) return; // what was typed stays
    state.texts.delete(key); input.value = '';
    input.blur();
  };
  const form = h('form', {
    class: 'li textfield', style: { ...place, color: it.textColor ?? '' },
    onsubmit: (e: Event) => { e.preventDefault(); go(); },
  }, it.label ? h('label', { class: 'name', for: input.id }, it.label) : null, h('div', { class: 'row' }, input,
    motion(h('button', { id: `go-${key}`, class: 'b p go', type: 'submit', 'aria-description': `Sends ${it.label || 'the text'}`, style: { background: it.color ?? '' } }, 'Go'), `${SURFACE}${key}`)));
  return form;
}

/** An XY pad: one finger sets two values. Sends at most about 30 points a second; the last one always goes. */
function xyView(v: SurfaceView, it: LayoutItem, place: Record<string, string>): HTMLElement {
  const key = `${v.id}:${it.id}`;
  const held = state.xy.get(key);
  let px = held?.[0] ?? it.value ?? 0.5, py = held?.[1] ?? it.valueY ?? 0.5;
  const dot = h('div', { class: 'dot' });
  const pad = h('div', { class: 'pad' }, dot);
  const readout = h('span', { class: 'm val' });
  const el = h('div', {
    id: `xy-${key}`, class: 'li xy', role: 'group', 'aria-label': it.label || 'XY pad',
    style: { ...place, color: it.textColor ?? '' },
  }, h('span', { class: 'name', 'aria-hidden': 'true' }, it.label || 'XY pad'), pad, readout);
  // A pad is two sliders to a screen reader and the keyboard.
  const slider = (axis: 'across' | 'up') => h('input', { id: `xy-${axis}-${key}`, class: 'sr', type: 'range', min: '0', max: '100', 'aria-label': `${it.label || 'XY pad'}, ${axis}`,
    oninput: (e: Event) => { const n = Number((e.target as HTMLInputElement).value) / 100; if (axis === 'across') set(n, py); else set(px, n); } });
  const across = slider('across'), up = slider('up');
  el.append(across, up); readout.setAttribute('aria-hidden', 'true');
  if (it.color) dot.style.background = it.color;
  const show = () => {
    dot.style.left = `${px * 100}%`; dot.style.top = `${(1 - py) * 100}%`;
    readout.textContent = `${Math.round(px * 100)} · ${Math.round(py * 100)}`;
    across.value = String(Math.round(px * 100)); up.value = String(Math.round(py * 100));
  };
  show();
  const set = (x: number, y: number) => {
    px = Math.min(1, Math.max(0, x)); py = Math.min(1, Math.max(0, y));
    state.xy.set(key, [px, py]); show();
    const now = Date.now(), wait = 33 - (now - (faderSent.get(key) ?? 0));
    clearTimeout(faderTimer.get(key));
    const go = () => {
      faderSent.set(key, Date.now()); faderTimer.delete(key);
      send({ type: 'xy', surfaceID: v.id, itemID: it.id, x: Math.round(px * 1000) / 1000, y: Math.round(py * 1000) / 1000 });
    };
    if (wait <= 0) go(); else faderTimer.set(key, window.setTimeout(go, wait));
  };
  const fromPointer = (e: PointerEvent) => {
    const r = pad.getBoundingClientRect();
    set((e.clientX - r.left) / r.width, (r.bottom - e.clientY) / r.height);
  };
  el.addEventListener('pointerdown', (e) => { e.preventDefault(); el.setPointerCapture(e.pointerId); state.dragging = true; el.classList.add('held'); el.classList.toggle('asking', !state.connected); tap(); fromPointer(e); });
  el.addEventListener('pointermove', (e) => { if (state.dragging && el.hasPointerCapture(e.pointerId)) fromPointer(e); });
  const end = () => {
    if (!state.dragging) return;
    letGo(el);
    window.setTimeout(() => state.xy.delete(key), 400);
  };
  el.addEventListener('pointerup', end);
  el.addEventListener('pointercancel', end);
  el.addEventListener('keydown', (e) => {
    const step = e.shiftKey ? 0.1 : 0.02;
    const moves: Record<string, [number, number]> = { ArrowUp: [0, step], ArrowDown: [0, -step], ArrowLeft: [-step, 0], ArrowRight: [step, 0] };
    if (e.key in moves) { e.preventDefault(); set(px + moves[e.key][0], py + moves[e.key][1]); }
  });
  return el;
}

/** A finger lifted off a fader or a pad. What the Mac sent meanwhile waits until the thumb has sprung back. */
let settling = 0;
function letGo(el: HTMLElement): void {
  state.dragging = false;
  el.classList.remove('held');
  settling = Date.now() + 320;
  window.setTimeout(() => {
    if (state.dragging) return; // the next touch's end does it
    settling = 0;
    const held = state.heldSnapshot; state.heldSnapshot = null;
    if (held) setSnapshot(held); else if (state.renderPending) render();
  }, 330);
}

/** Per fader, so two fingers on two faders each keep their own last value. */
const faderSent = new Map<string, number>();

/** A fader's value as text, matching the Mac's SurfaceItem.ValueFormat. */
function faderText(format: string | undefined, value: number): string {
  const v = Math.min(1, Math.max(0, value));
  switch (format) {
    case 'midi': return String(Math.round(v * 127));
    case 'decibels': {
      const db = 48 * Math.log10(v / 0.75);
      if (v <= 0 || db < -90) return '−∞ dB';
      const r = Math.round(db * 10) / 10;
      return r === 0 ? '0.0 dB' : `${r > 0 ? '+' : '−'}${Math.abs(r).toFixed(1)} dB`;
    }
    case 'pan': {
      const c = Math.round((v - 0.5) * 200);
      return c === 0 ? 'C' : c < 0 ? `L${-c}` : `R${c}`;
    }
    default: return `${Math.round(v * 100)}%`;
  }
}
const faderTimer = new Map<string, number>();

function faderView(v: SurfaceView, it: LayoutItem, place: Record<string, string>): HTMLElement {
  const key = `${v.id}:${it.id}`;
  const vertical = it.height >= it.width;
  const relative = it.relative === true;
  const value = relative ? 0.5 : state.faders.get(key) ?? it.value ?? 0;
  // Relative faders: where the finger was when the last move was counted, and moves not yet sent.
  let lastX: number | null = null, dragStart = 0.5, unsent = 0;
  // Drag-mode faders: where the finger and the fader were when the touch began.
  const drags = !relative && it.touch === 'drag';
  let grab: { at: number; from: number } | null = null;
  const readoutText = (x: number) => relative ? (Math.abs(x - dragStart) < 0.005 ? '0' : `${x > dragStart ? '+' : '−'}${Math.round(Math.abs(x - dragStart) * 100)}`) : faderText(it.format, x);
  const fill = h('div', { class: 'fill' });
  const thumb = h('div', { class: 'thumb' });
  const readout = h('span', { class: 'm val' }, readoutText(value));
  const track = h('div', { class: 'track' }, fill, thumb);
  const el = h('div', {
    id: `fader-${key}`, class: `li fader${vertical ? '' : ' horizontal'}`, role: 'slider', tabindex: '0', 'aria-label': it.label || 'Fader',
    'aria-valuemin': '0', 'aria-valuemax': '100', 'aria-valuenow': String(Math.round(value * 100)), 'aria-orientation': vertical ? 'vertical' : 'horizontal',
    style: { ...place, color: it.textColor ?? '' },
  }, h('span', { class: 'name' }, it.label), track, readout);
  const show = (x: number) => {
    // The thumb travels inside the track, so it never covers the name or the readout.
    const at = `calc(${x} * (100% - 22px))`, filled = `calc(${x} * (100% - 22px) + 11px)`;
    if (vertical) { fill.style.height = filled; thumb.style.bottom = at; } else { fill.style.width = filled; thumb.style.left = at; }
    el.setAttribute('aria-valuenow', String(Math.round(x * 100)));
    el.setAttribute('aria-valuetext', relative ? `Moved ${readoutText(x)}` : faderText(it.format, x));
    readout.textContent = readoutText(x);
  };
  if (it.color) fill.style.background = it.color;
  // A relative fader has no position to fill up to; it rests in the middle, marked by a centre line.
  if (relative) { fill.style.display = 'none'; el.classList.add('relative'); }
  show(value);
  // A relative fader sends how far it moved, adding up moves held back by the throttle.
  const nudge = (d: number) => {
    unsent += d;
    const now = Date.now(), wait = 33 - (now - (faderSent.get(key) ?? 0));
    clearTimeout(faderTimer.get(key));
    const go = () => {
      faderSent.set(key, Date.now()); faderTimer.delete(key);
      const delta = Math.round(unsent * 1000) / 1000; unsent = 0;
      if (delta !== 0) send({ type: 'fader', surfaceID: v.id, itemID: it.id, delta });
    };
    if (wait <= 0) go(); else faderTimer.set(key, window.setTimeout(go, wait));
  };
  const set = (x: number) => {
    x = Math.min(1, Math.max(0, x));
    if (relative) {
      show(x);
      if (lastX === null) { lastX = x; dragStart = x; show(x); return; }
      const d = x - lastX; lastX = x;
      if (d !== 0) nudge(d);
      return;
    }
    state.faders.set(key, x); show(x);
    // About 30 messages a second at most; the last value always goes.
    const now = Date.now(), wait = 33 - (now - (faderSent.get(key) ?? 0));
    clearTimeout(faderTimer.get(key));
    const go = () => { faderSent.set(key, Date.now()); faderTimer.delete(key); send({ type: 'fader', surfaceID: v.id, itemID: it.id, value: Math.round(x * 1000) / 1000 }); };
    if (wait <= 0) go(); else faderTimer.set(key, window.setTimeout(go, wait));
  };
  const fromPointer = (e: PointerEvent, starting = false) => {
    const r = track.getBoundingClientRect();
    // Match the thumb's travel: 11 points of track at each end are past 0% and 100%. The rect is already scaled.
    const k = r.height / track.offsetHeight || 1, pad = 11 * k;
    const at = vertical ? (r.bottom - pad - e.clientY) / (r.height - 2 * pad) : (e.clientX - r.left - pad) / (r.width - 2 * pad);
    if (!drags) { set(at); return; }
    // Drag mode: the touch itself changes nothing; the fader then moves by as much as the finger does.
    if (starting || !grab) { grab = { at, from: state.faders.get(key) ?? value }; return; }
    set(grab.from + at - grab.at);
  };
  el.addEventListener('pointerdown', (e) => { e.preventDefault(); el.setPointerCapture(e.pointerId); state.dragging = true; el.classList.add('held'); el.classList.toggle('asking', !state.connected); tap(); fromPointer(e, true); });
  el.addEventListener('pointermove', (e) => { if (state.dragging && el.hasPointerCapture(e.pointerId)) fromPointer(e); });
  const end = () => {
    if (!state.dragging) return;
    grab = null;
    // A fader with a release command says when the finger lifts; a relative one says how far the drag went.
    if (it.release) {
      const msg: Record<string, unknown> = { type: 'faderRelease', surfaceID: v.id, itemID: it.id };
      if (relative && lastX !== null) msg.total = Math.round((lastX - dragStart) * 1000) / 1000;
      send(msg);
    }
    // Spring back to the middle, ready for the next move.
    if (relative) { lastX = null; dragStart = 0.5; show(0.5); }
    letGo(el);
    // The Mac now has the value; drop the local copy so other phones' moves show here.
    window.setTimeout(() => state.faders.delete(key), 400);
  };
  el.addEventListener('pointerup', end);
  el.addEventListener('pointercancel', end);
  el.addEventListener('keydown', (e) => {
    const step = e.shiftKey ? 0.1 : 0.02;
    if (relative) {
      const d: Record<string, number> = { ArrowUp: step, ArrowRight: step, ArrowDown: -step, ArrowLeft: -step };
      if (e.key in d) { e.preventDefault(); nudge(d[e.key]); }
      return;
    }
    const cur = state.faders.get(key) ?? value;
    const map: Record<string, number> = { ArrowUp: cur + step, ArrowRight: cur + step, ArrowDown: cur - step, ArrowLeft: cur - step, Home: 0, End: 1 };
    if (e.key in map) { e.preventDefault(); set(map[e.key]); }
  });
  return el;
}

// Text stand-ins for common SF Symbols, for when the Mac couldn't draw one.
const SYMBOL_GLYPHS: Record<string, string> = {
  'play.fill': '▶', play: '▶', 'stop.fill': '■', stop: '■', 'record.circle': '●', 'record.circle.fill': '●', 'pause.fill': '❚❚',
  'backward.end.fill': '⏮', 'forward.end.fill': '⏭', 'arrow.uturn.backward': '↶', 'arrow.uturn.forward': '↷', 'mic.fill': '🎙', mic: '🎙',
  'speaker.wave.2.fill': '🔊', 'speaker.slash.fill': '🔇', 'scissors': '✂', 'plus': '+', 'minus': '−', 'star.fill': '★', 'checkmark': '✓',
  'xmark': '✕', 'folder.fill': '📁', 'square.and.arrow.down': '⇩', 'square.and.arrow.up': '⇧', 'metronome': '♩', 'repeat': '⟳',
  playpause: '⏯', flag: '⚑', 'speaker.slash': '🔇', 'chevron.right': '›', 'chevron.left': '‹',
  'arrow.left.and.right': '↔', shuffle: '⇄', link: '🔗', bolt: '⚡', 'hand.raised': '✋', pianokeys: '🎹', headphones: '🎧', timer: '⏱',
  'doc.on.doc': '⧉', crop: '⌗', 'wand.and.stars': '✦', 'paintpalette': '🎨', 'list.bullet': '☰', 'slider.vertical.3': '☷',
  'arrow.clockwise': '↻', 'music.note.list': '♫', 'magnifyingglass': '⌕',
};

/** An icon. With `tile`, a symbol sits on a tile in its own color, as on the Mac and the Stream Deck. */
function iconFor(icon: string | undefined, tile = false): Child {
  const child = drawIcon(icon);
  const colors = icon ? state.snapshot?.iconTiles?.[icon] ?? hitIcons.get(icon)?.iconTile : undefined;
  if (!tile || !child || !colors) return child;
  return h('span', { class: 'tile', 'aria-hidden': 'true', style: {
    backgroundImage: `linear-gradient(${colors[0]}, ${colors[1]})`,
    // Lights the key around it, as in the app. 47 is 28% in hex.
    boxShadow: `inset 0 1px 0 rgb(255 255 255 / 0.35), 0 1px 2px rgb(0 0 0 / 0.3), 0 0 34px 8px ${colors[0]}47`,
  } }, child);
}

/** Icons of commands found by search, which the Mac sends with them. */
const hitIcons = new Map<string, SearchHit>();

function drawIcon(icon: string | undefined): Child {
  if (!icon) return null;
  const data = state.snapshot?.icons?.[icon] ?? hitIcons.get(icon)?.picture;
  // The data URL comes from the Mac, but only data:image URLs are used, never anything that loads from elsewhere.
  if (data && data.startsWith('data:image/')) {
    if (icon.startsWith('sf:')) {
      // A mask, so the symbol takes the key's text color.
      return h('span', { class: 'ic sym', 'aria-hidden': 'true', style: { webkitMaskImage: `url("${data}")`, maskImage: `url("${data}")` } });
    }
    return h('img', { class: 'ic img', alt: '', src: data });
  }
  if (icon.startsWith('sf:')) {
    const glyph = SYMBOL_GLYPHS[icon.slice(3)];
    return glyph ? h('span', { class: 'ic', 'aria-hidden': 'true' }, glyph) : null;
  }
  if (icon.includes('/') || icon.includes('.')) return null;
  return h('span', { class: 'ic', 'aria-hidden': 'true' }, icon);
}

function selectDeck(id: string, back = false): void {
  if (id !== state.deckID) enter('deck');
  document.getElementById('app')?.classList.toggle('back', back);
  state.deckID = id; localStorage.setItem(KEYS.deck, id); render();
}

function mixerView(): HTMLElement[] {
  const s = state.snapshot!;
  const room = s.room ?? s.macName;
  const banks = Math.max(1, Math.ceil(s.mixer.length / 4));
  state.bank = Math.min(state.bank, banks - 1);
  const header = h('header', { class: 'top f' }, h('div', { class: 'g' }, h('div', { class: 'm' }, room), h('h2', { style: { fontSize: '20px' } }, 'Mixer')),
    s.mixer.length > 0 && h('span', { class: 't' }, `Bank ${state.bank + 1} of ${banks}`));
  if (s.mixer.length === 0) {
    return [header, entering(emptyState('fader', 'No mixer connection yet', 'Faders appear here when the Mac has a native connection to your DAW. Decks and commands work now.'), 'screen')];
  }
  const strips = h('main', { class: 'mixer' });
  for (const ch of s.mixer.slice(state.bank * 4, state.bank * 4 + 4)) {
    const id = `f-${ch.id}`;
    strips.append(h('div', { class: 'c k strip' },
      h('label', { for: id, style: { fontWeight: '600', fontSize: '13px' } }, ch.name),
      h('span', { class: 'm' }, `${ch.volumeDB.toFixed(1)} dB`),
      h('input', { id, type: 'range', min: '-60', max: '12', step: '0.5', value: String(ch.volumeDB), oninput: (e: Event) => send({ type: 'mixer', channel: ch.id, param: 'volume', value: Number((e.target as HTMLInputElement).value) }) }),
      h('button', { class: `b lamp mute${ch.muted ? ' on' : ''}`, type: 'button', 'aria-pressed': String(ch.muted), 'aria-label': `Mute ${ch.name}`, onclick: () => send({ type: 'mixer', channel: ch.id, param: 'mute', value: !ch.muted }) }, 'M'),
      h('button', { class: `b lamp solo${ch.soloed ? ' on' : ''}`, type: 'button', 'aria-pressed': String(ch.soloed), 'aria-label': `Solo ${ch.name}`, onclick: () => send({ type: 'mixer', channel: ch.id, param: 'solo', value: !ch.soloed }) }, 'S')));
  }
  return [header, strips,
    h('div', { class: 'f', style: { padding: '12px 16px', gap: '10px' } },
      h('button', { class: 'b g', type: 'button', disabled: state.bank === 0, onclick: () => { state.bank--; render(); } }, svg(ICONS.back, 14), 'Previous bank'),
      h('button', { class: 'b g', type: 'button', disabled: state.bank >= banks - 1, onclick: () => { state.bank++; render(); } }, 'Next bank', svg(ICONS.next, 14)))];
}

let searchTimer = 0;
function searchView(): HTMLElement[] {
  const input = h('input', {
    id: 'q', class: 'i', type: 'search', placeholder: 'Search commands', value: state.query, autocomplete: 'off',
    oninput: (e: Event) => {
      state.query = (e.target as HTMLInputElement).value;
      clearTimeout(searchTimer);
      searchTimer = window.setTimeout(() => send({ type: 'search', query: state.query }), 120);
    },
  });
  return [
    h('header', { class: 'top k', style: { gap: '10px' } }, h('h2', { style: { fontSize: '20px' } }, 'Run a command'),
      h('label', { for: 'q', class: 'sr' }, 'Search commands'), h('div', { class: 'find' }, art('search', 20), input)),
    entering(h('div', { class: 'results', id: 'results' }, ...resultRows()), 'screen'),
  ];
}

function resultRows(): HTMLElement[] {
  if (!state.query) return [emptyState('search', 'Run any command', 'Type part of its name. Letters can skip, so "nvt" finds New vocal track.')];
  if (state.results.length === 0) return [emptyState('search', 'No matches', 'Try fewer letters.')];
  return state.results.map((r) => { const key = `command:${r.id}`, on = state.running.has(key); return motion(h('div', { class: 'row hit' },
    iconFor(r.icon, true) ?? tileOf('play', 'purple', 34),
    h('div', { class: 'g' }, h('div', { style: { fontWeight: '600' } }, r.title), h('div', { class: 's', style: { fontSize: '13px' } }, r.subtitle)),
    // The light goes round it while the command runs, as round a key. The mark on the icon then says how it ended.
    motion(h('button', { id: `run-${r.id}`, class: 'b p run', type: 'button', 'aria-label': `Run ${r.title}`, 'aria-description': on ? 'Running' : undefined, onclick: () => {
      if (live()) {
        state.running.add(key); say(`Running ${r.title}`); render();
        // The Mac may never say how it ended, such as when it quits.
        window.setTimeout(() => { if (state.running.delete(key)) render(); }, 60000);
      }
      send({ type: 'run', commandID: r.id }, key);
    } }, svg(ICONS.play, 14), 'Run'), `run ${key}`, on)), key); });
}

function renderResults(): void {
  const el = document.getElementById('results');
  if (el) el.replaceChildren(...resultRows()); else render();
}

function pairView(): HTMLElement {
  if (IN_MAC_WINDOW) {
    return h('main', { class: 'k pair' },
      h('div', { class: 'hero lock' }, art('lock', 84)),
      h('h1', {}, 'Not signed in'),
      h('p', { class: 's' }, 'This window was removed from paired devices. Close it and open Run > Deck Window again.'));
  }
  const paired = !!state.token;
  const s = state.snapshot;
  const codeInput = h('input', { id: 'pc', class: 'i code', type: 'text', inputmode: 'numeric', autocomplete: 'one-time-code', maxlength: '7', placeholder: '6 digits' });
  const main = h('main', { class: 'k pair' },
    !paired && h('div', { class: 'hero phone' }, art('phone', 84)),
    h('div', { class: 'm' }, `${s?.appName ?? 'SonicFlow'} remote`),
    h('h1', {}, paired ? 'Macs' : 'Pair with a Mac'),
    !paired && h('p', { class: 's' }, 'Open Devices in SonicFlow on your Mac and choose Pair. Then scan the code it shows.'),
    !paired && scanButton(codeInput),
    state.scanning && h('video', { id: 'scan', class: 'scan', autoplay: true, playsinline: true, muted: true }),
    !paired && h('form', { class: 'k', style: { gap: '6px' }, onsubmit: (e: Event) => { e.preventDefault(); void pair(codeInput.value); } },
      h('label', { for: 'pc', class: 'm' }, 'Or type the pairing code'),
      h('div', { class: 'f' }, codeInput, h('button', { class: 'b', type: 'submit', disabled: state.pairing }, state.pairing ? 'Pairing…' : 'Pair')),
      state.pairError && h('p', { class: 'problem f', role: 'alert' }, markOf('er'), state.pairError)),
    h('section', { class: 'c', style: { padding: '4px 16px' }, 'aria-label': 'Macs on this network' },
      h('div', { class: 'row' }, h('h2', { class: 'g' }, 'Macs on this Wi-Fi')),
      h('div', { class: 'row' },
        art('laptop', 34),
        h('div', { class: 'g' }, h('div', { style: { fontWeight: '600' } }, s?.room ?? s?.macName ?? location.hostname),
          h('div', { class: `s f paired${paired ? ' ok' : ''}` }, paired && svg(ICONS.check, 12), paired ? 'Paired' : 'Not paired')),
        paired ? h('button', { class: 'b', type: 'button', onclick: () => show('deck') }, 'Open', svg(ICONS.next, 14)) : null),
      h('form', { class: 'row', onsubmit: (e: Event) => { e.preventDefault(); const v = (document.getElementById('other') as HTMLInputElement).value.trim(); if (v) location.href = /^https?:/.test(v) ? v : `https://${v}`; } },
        h('label', { for: 'other', class: 'sr' }, 'Another Mac address'),
        h('input', { id: 'other', class: 'i g', type: 'text', placeholder: 'Another room: control.local:8443', autocapitalize: 'off' }),
        h('button', { class: 'b', type: 'submit' }, 'Go'))),
    h('section', { class: 'c k', 'aria-label': 'This device' }, h('h2', {}, 'On this device'),
      toggle('Keep screen awake', tileOf('sun', 'amber', 28), state.settings.awake, (v) => { state.settings.awake = v; localStorage.setItem(KEYS.awake, String(v)); void updateWakeLock(); }),
      // Safari on iPhone has no vibration for web pages.
      'vibrate' in navigator && toggle('Haptic tap on press', tileOf('buzz', 'purple', 28), state.settings.haptic, (v) => { state.settings.haptic = v; localStorage.setItem(KEYS.haptic, String(v)); }),
      toggle('Left-handed layout', tileOf('left', 'teal', 28), state.settings.left, (v) => { state.settings.left = v; localStorage.setItem(KEYS.left, String(v)); render(); }),
      paired && h('button', { class: 'b danger', type: 'button', onclick: () => { forget(); enter('screen'); toast('Unpaired. Use a new code to pair again.', 'no'); } }, svg(ICONS.cross, 14), 'Unpair this device')),
    h('p', { class: 's', style: { fontSize: '13px', marginTop: 'auto' } }, 'Works on local Wi-Fi only. This device can run commands and read state. It can’t edit commands or read files.'));
  return entering(main, 'screen');
}

/** A switch: green when it's on. */
function toggle(label: string, icon: HTMLElement, on: boolean, change: (v: boolean) => void): HTMLElement {
  return h('label', { class: 'f tick' }, icon, h('span', { class: 'g' }, label),
    h('input', { id: `set-${label.replace(/\W+/g, '-')}`, class: 'switch', type: 'checkbox', role: 'switch', checked: on, onchange: (e: Event) => { const v = (e.target as HTMLInputElement).checked; window.setTimeout(() => change(v), 220); } }));
}

function scanButton(codeInput: HTMLInputElement): HTMLElement {
  const supported = 'BarcodeDetector' in window && !!navigator.mediaDevices?.getUserMedia;
  return h('button', {
    class: 'b p', type: 'button', style: { minHeight: '56px', fontSize: '16px' },
    onclick: () => {
      if (!supported) { toast('Point your camera app at the QR code on the Mac. It opens this page and pairs.', 'no'); codeInput.focus(); return; }
      void scanQR();
    },
  }, svg(ICONS.qr, 24), state.scanning ? 'Scanning…' : 'Scan QR code');
}

async function scanQR(): Promise<void> {
  state.scanning = true; render();
  const video = document.getElementById('scan') as HTMLVideoElement;
  const stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'environment' } });
  video.srcObject = stream;
  const Detector = (window as unknown as { BarcodeDetector: new (o: object) => { detect(v: HTMLVideoElement): Promise<{ rawValue: string }[]> } }).BarcodeDetector;
  const detector = new Detector({ formats: ['qr_code'] });
  const stop = () => { stream.getTracks().forEach((t) => t.stop()); state.scanning = false; };
  for (let i = 0; i < 300 && state.scanning; i++) {
    const codes = await detector.detect(video).catch(() => []);
    const hit = codes.map((c) => c.rawValue).find((v) => /pair=\d{6}/.test(v));
    if (hit) {
      stop();
      const url = new URL(hit);
      if (url.host !== location.host) { location.href = hit; return; }
      await pair(/pair=(\d{6})/.exec(hit)![1]);
      return;
    }
    await new Promise((r) => setTimeout(r, 100));
  }
  stop(); render();
}

function bottomNav(): HTMLElement {
  const item = (v: View, label: string, icon: typeof ART[number]) => h('button', { class: 'b g', type: 'button', 'aria-current': state.view === v ? 'page' : undefined,
    onclick: () => { show(v); if (v === 'search') (document.getElementById('q') as HTMLInputElement | null)?.focus(); } }, art(icon, 26), label);
  const items = [item('deck', 'Deck', 'decks'), item('mixer', 'Mixer', 'fader'), item('search', 'Search', 'search')];
  if (!IN_MAC_WINDOW) items.push(item('macs', 'Macs', 'laptop'));
  return h('nav', { class: 'f bottom', 'aria-label': 'Sections' }, ...items);
}

// MARK: Start

function start(): void {
  const m = /pair=(\d{6})/.exec(location.hash);
  // A link from the Mac's surface designer opens that surface (#surface=ID, after pairing if the link pairs too).
  const want = /surface=([^&]+)/.exec(location.hash);
  if (want) { state.deckID = SURFACE + decodeURIComponent(want[1]); localStorage.setItem(KEYS.deck, state.deckID); state.view = 'deck'; }
  if (m && !state.token) void pair(m[1]);
  if (!state.token) state.view = 'macs';
  render();
  connect();
  void updateWakeLock();
  window.addEventListener('resize', () => fitLayout());
  document.addEventListener('visibilitychange', () => { wakeLock = null; void updateWakeLock(); if (document.visibilityState === 'visible' && state.token && !state.connected) connect(); });
  if ('serviceWorker' in navigator && location.protocol === 'https:') navigator.serviceWorker.register('sw.js').catch(() => undefined);
}

start();
