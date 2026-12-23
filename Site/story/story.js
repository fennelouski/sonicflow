// The scroll story on the home page: a button deck, a rack, a run log and a phone in one tall room.
// Scroll position is the only input: every pose, lamp and screen is worked out from it, so scrolling
// back up runs the command backwards. Nothing here is needed to read the page; without WebGL, or with
// reduced motion, the page shows still pictures of the same scenes (Site/story/*.jpg).
import * as THREE from './three.module.min.js';

const root = document.documentElement;
const canvas = document.getElementById('stage');
const sections = [...document.querySelectorAll('[data-ch]')];
const DECKS = JSON.parse(document.getElementById('decks').textContent);

const AMBER = '#F2A93B', TEAL = '#4FD1B5', RED = '#FF6F5E', INK = '#EDF2F5', MUTE = '#A4B1BC';
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
const lerp = (a, b, t) => a + (b - a) * t;
const ramp = (v, a, b) => { const t = clamp((v - a) / (b - a)); return t * t * (3 - 2 * t); };

// MARK: Drawing on surfaces

const COND = "600 {}px 'IBM Plex Sans Condensed','IBM Plex Sans',sans-serif";
const MONO = "500 {}px 'IBM Plex Mono',monospace";
const font = (f, px) => f.replace('{}', px);

function surface(w, h, draw) {
  const c = document.createElement('canvas');
  c.width = w; c.height = h;
  const g = c.getContext('2d');
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = 8;
  const paint = (...a) => { g.setTransform(1, 0, 0, 1, 0, 0); g.clearRect(0, 0, w, h); draw(g, w, h, ...a); t.needsUpdate = true; };
  return { t, paint };
}

// Line icons on a 24 grid, by the SF Symbol each deck key names.
const ICONS = {
  'square.and.arrow.up': 'M12 15V4M8 7.500l4-3.500 4 3.500M6 11v9h12v-9',
  'square.and.arrow.down': 'M12 3v11M8 10.500l4 3.500 4-3.500M6 11v9h12v-9',
  'square.and.arrow.down.on.square': 'M13 2v9M9.500 8l3.500 3 3.500-3M8 9v8h11V9M5 12v9h11',
  'square.stack': 'M5 10h14v10H5zM7 7h10M9 4h6',
  'square.on.square': 'M4 9h11v11H4zM9 5h11v11',
  'doc.on.doc': 'M8 3h7l4 4v10H8zM5 7v14h10',
  'rectangle.2.swap': 'M4 5h7v9H4zM13 10h7v9h-7zM14 5h4v3M10 19H6v-3',
  playpause: 'M4 5l9 7-9 7zM16 5v14M20 5v14',
  waveform: 'M4 10v4M8 6v12M12 3v18M16 7v10M20 10v4',
  pianokeys: 'M4 5h16v14H4zM9.300 5v14M14.600 5v14M9.300 5v8M14.600 5v8',
  'record.circle': 'M12 21a9 9 0 100-18 9 9 0 000 18zM12 15.500a3.500 3.500 0 100-7 3.500 3.500 0 000 7z',
  repeat: 'M5 11V9a3 3 0 013-3h11M16 3l3 3-3 3M19 13v2a3 3 0 01-3 3H5M8 21l-3-3 3-3',
  metronome: 'M9 3h6l4 18H5zM12 15l6-9M7 15h10',
  timer: 'M12 21a8 8 0 100-16 8 8 0 000 16zM12 9v4l3 2M10 2h4',
  flag: 'M6 21V4h11l-2 4 2 4H6',
  's.circle': 'M12 21a9 9 0 100-18 9 9 0 000 18zM14.500 9.500c-.5-1-1.500-1.500-2.500-1.500-1.500 0-2.500.8-2.500 2s1 1.700 2.500 2 2.500.8 2.500 2-1 2-2.500 2-2-.5-2.500-1.500',
  'speaker.slash': 'M4 10v4h3l5 4V6l-5 4zM16 9l5 6M21 9l-5 6',
  'plus.square.on.square': 'M4 9h11v11H4zM9 5h11v11M9.500 12v5M7 14.500h5',
  scissors: 'M7 9a3 3 0 100-6 3 3 0 000 6zM7 21a3 3 0 100-6 3 3 0 000 6zM9 8l11 9M9 16l11-9',
  'rectangle.compress.vertical': 'M4 12h16M12 3v6M9 6.500L12 9l3-2.500M12 21v-6M9 17.500l3-2.500 3 2.500',
  'arrow.uturn.backward': 'M9 5L4 10l5 5M4 10h10a5 5 0 010 10h-3',
};

function wrapLabel(g, text, max) {
  const lines = [''];
  for (const w of text.split(' ')) {
    const next = (lines.at(-1) + ' ' + w).trim();
    if (g.measureText(next).width > max && lines.at(-1)) lines.push(w); else lines[lines.length - 1] = next;
  }
  return lines;
}

function keyFace(key, bg, ink) {
  const s = surface(256, 256, (g, w, h) => {
    g.fillStyle = bg; g.fillRect(0, 0, w, h);
    if (!key) return;
    const d = ICONS[(key.icon || '').replace('sf:', '')];
    g.font = font(COND, 38);
    const lines = wrapLabel(g, key.label, 220);
    const lh = 40, top = d ? 158 - (lines.length - 1) * 14 : 128 - (lines.length - 1) * 20;
    if (d) {
      g.save(); g.translate(86, lines.length > 2 ? 18 : 34); g.scale(3.5, 3.5);
      g.strokeStyle = ink; g.lineWidth = 1.7; g.lineCap = g.lineJoin = 'round'; g.stroke(new Path2D(d)); g.restore();
    }
    g.fillStyle = ink; g.textAlign = 'center'; g.textBaseline = 'middle';
    lines.forEach((l, i) => g.fillText(l, 128, top + i * lh));
  });
  s.paint();
  return s.t;
}

// MARK: Geometry

function roundedRect(w, h, r) {
  const s = new THREE.Shape(), x = -w / 2, y = -h / 2;
  s.moveTo(x + r, y); s.lineTo(x + w - r, y); s.absarc(x + w - r, y + r, r, -Math.PI / 2, 0);
  s.lineTo(x + w, y + h - r); s.absarc(x + w - r, y + h - r, r, 0, Math.PI / 2);
  s.lineTo(x + r, y + h); s.absarc(x + r, y + h - r, r, Math.PI / 2, Math.PI);
  s.lineTo(x, y + r); s.absarc(x + r, y + r, r, Math.PI, Math.PI * 1.5);
  return s;
}
/** A box with rounded corners and a softened edge; its front face sits at z = 0. */
function slab(w, h, d, r, bevel = 0.03) {
  const g = new THREE.ExtrudeGeometry(roundedRect(w - bevel * 2, h - bevel * 2, Math.max(r - bevel, 0.01)),
    { depth: d - bevel * 2, bevelSize: bevel, bevelThickness: bevel, bevelSegments: 4, curveSegments: 10 });
  g.translate(0, 0, -d + bevel);
  return g;
}
/** A flat rounded face with 0 to 1 texture coordinates. */
function face(w, h, r) {
  const g = new THREE.ShapeGeometry(roundedRect(w, h, r), 8), p = g.attributes.position, uv = g.attributes.uv;
  for (let i = 0; i < p.count; i++) uv.setXY(i, p.getX(i) / w + 0.5, p.getY(i) / h + 0.5);
  return g;
}

// MARK: The room

const UNIT_TOP = -7.6, UNIT_GAP = 1.42, W = 6.6, H = 1.34;
const unitY = (i) => UNIT_TOP - i * UNIT_GAP;
const LOG_Y = unitY(5) - 2.62, PHONE_Y = LOG_Y - 8.4;

function start() {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
  renderer.toneMapping = THREE.NeutralToneMapping;
  renderer.toneMappingExposure = 1.25;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;

  const scene = new THREE.Scene();
  scene.background = new THREE.Color('#0B1014');
  scene.fog = new THREE.Fog('#0B1116', 22, 60);
  const camera = new THREE.PerspectiveCamera(26, 1, 0.5, 120);
  const add = (geo, mat, x = 0, y = 0, z = 0, parent = scene, shadow = true) => {
    const m = new THREE.Mesh(geo, mat);
    m.position.set(x, y, z); m.castShadow = shadow; m.receiveShadow = true;
    parent.add(m);
    return m;
  };
  const std = (color, roughness, metalness = 0, more = {}) => new THREE.MeshStandardMaterial({ color, roughness, metalness, ...more });

  // Studio reflections: softboxes in a dark room, baked once.
  {
    const env = new THREE.Scene();
    env.background = new THREE.Color('#0d141a');
    const box = (c, k, sx, sy, sz, x, y, z) => {
      const m = new THREE.Mesh(new THREE.BoxGeometry(sx, sy, sz), new THREE.MeshBasicMaterial({ color: new THREE.Color(c).multiplyScalar(k) }));
      m.position.set(x, y, z); env.add(m);
    };
    box('#dfeaf2', 9, 7, 0.2, 5, 0, 9, 3);
    box('#cfe0ee', 5, 0.2, 9, 2.4, -10, 2, 5);
    box('#ffd9a8', 4, 0.2, 5, 2, 10, 1, 4);
    box('#8fb2d0', 1.2, 12, 5, 0.2, 0, 2, 14);
    const pm = new THREE.PMREMGenerator(renderer);
    scene.environment = pm.fromScene(env, 0.02).texture;
    scene.environmentIntensity = 0.55;
    pm.dispose();
  }

  const M = {
    body: std('#141B21', 0.55, 0.25),
    steel: std('#B9C3CA', 0.28, 1),
    dark: std('#0B0F12', 0.7),
    wood: std('#5A3A25', 0.62),
    slat: std('#2C3236', 0.9),
    wall: std('#111517', 1),
    glass: std('#06090B', 0.12),
    knob: std('#12171B', 0.42, 0.1),
    cream: std('#E8E4D8', 0.5),
  };

  // Wood grain, painted once.
  {
    const s = surface(1024, 256, (g, w, h) => {
      g.fillStyle = '#6B452C'; g.fillRect(0, 0, w, h);
      for (let i = 0; i < 130; i++) {
        const y = (i * 61.8) % h, a = 0.05 + ((i * 7) % 10) / 70;
        g.strokeStyle = i % 3 ? `rgba(38,20,10,${a})` : `rgba(190,130,84,${a})`; g.lineWidth = 0.6 + (i % 4) * 0.6;
        g.beginPath(); g.moveTo(0, y);
        for (let x = 0; x <= w; x += 32) g.lineTo(x, y + Math.sin(x / 150 + i) * 5 + Math.sin(x / 47 + i * 2) * 1.3);
        g.stroke();
      }
    });
    s.paint(); s.t.wrapS = s.t.wrapT = THREE.RepeatWrapping; s.t.repeat.set(0.12, 0.6);
    M.wood.map = s.t; M.wood.color.set('#B8A89C');
  }

  // Slatted diffuser wall, running the full height of the room.
  const top = 14, bottom = PHONE_Y - 14, tall = top - bottom;
  add(new THREE.PlaneGeometry(70, tall), M.wall, 0, (top + bottom) / 2, -3.4, scene, false);
  {
    const n = 78, slats = new THREE.InstancedMesh(new THREE.BoxGeometry(0.34, tall, 1), M.slat, n), m = new THREE.Matrix4();
    const depth = [0.3, 0.9, 0.5, 1.2, 0.7, 0.4, 1.05];
    for (let i = 0; i < n; i++) {
      const d = depth[(i * 5) % 7];
      m.makeScale(1, 1, d); m.setPosition((i - n / 2) * 0.62, (top + bottom) / 2, -3.4 + d / 2); slats.setMatrixAt(i, m);
    }
    slats.receiveShadow = slats.castShadow = true; slats.frustumCulled = false;
    scene.add(slats);
  }

  const key = new THREE.DirectionalLight('#EAF2F8', 2.3);
  key.castShadow = true;
  key.shadow.mapSize.set(2048, 2048);
  Object.assign(key.shadow.camera, { left: -9, right: 9, top: 9, bottom: -9, near: 1, far: 40 });
  key.shadow.bias = -0.0004; key.shadow.normalBias = 0.02; key.shadow.radius = 5;
  scene.add(key, key.target);
  const warm = new THREE.SpotLight('#FFD3A3', 150, 30, 0.75, 0.9, 1.7);
  scene.add(warm, warm.target);

  // MARK: Deck

  const deck = new THREE.Group();
  scene.add(deck);
  add(slab(5.2, 4.25, 0.72, 0.42, 0.07), M.body, 0, 0, 0, deck);
  add(face(4.72, 3.62, 0.24), M.dark, 0, 0, 0.004, deck, false);
  const keyGeo = slab(0.98, 0.98, 0.34, 0.17, 0.045), faceGeo = face(0.88, 0.88, 0.13);
  const sets = [DECKS.pt, DECKS.logic, DECKS.live, DECKS.pt];
  const faces = sets.map((d, n) => (n === 3 ? null : d.map((k) => keyFace(k, '#26343F', INK))));
  faces[3] = faces[0];
  const HOT = DECKS.pt.findIndex((k) => k && k.label === 'Save as next version');
  const hotFace = keyFace(DECKS.pt[HOT], AMBER, '#141517'), okFace = keyFace(DECKS.pt[HOT], '#17443C', TEAL);
  const keys = Array.from({ length: 12 }, (_, i) => {
    const col = i % 4, row = Math.floor(i / 4), g = new THREE.Group();
    g.position.set((col - 1.5) * 1.15, (1 - row) * 1.15, 0.26);
    deck.add(g);
    add(keyGeo, std('#1B252D', 0.35, 0.1), 0, 0, 0, g);
    const mat = std('#05080A', 0.22, 0, { emissive: '#ffffff', emissiveMap: faces[0][i], emissiveIntensity: 0.9 });
    add(faceGeo, mat, 0, 0, 0.003, g, false);
    return { g, mat, delay: (col + row) / 5 };
  });
  const glow = new THREE.PointLight(AMBER, 0, 7, 1.6);
  glow.position.set(keys[HOT].g.position.x - 0.2, keys[HOT].g.position.y - 0.35, 1.9);
  deck.add(glow);
  // The shelf it leans on.
  add(slab(15, 0.34, 3.6, 0.04, 0.03), M.wood, 0, -2.31, 1.5);

  // MARK: Rack

  const railTop = UNIT_TOP + H / 2 + 0.3, railEnd = LOG_Y - 2.05, railMid = (railTop + railEnd) / 2, railH = railTop - railEnd;
  for (const s of [-1, 1]) add(slab(0.42, railH, 2.4, 0.08, 0.04), M.wood, s * (W / 2 + 0.24), railMid, 0.16);
  for (const y of [railTop + 0.12, railEnd - 0.12]) add(slab(W + 0.9, 0.26, 2.4, 0.06, 0.04), M.wood, 0, y, 0.16);
  add(new THREE.PlaneGeometry(W, railH), M.dark, 0, railMid, -1.2, scene, false);

  const screwGeo = new THREE.CylinderGeometry(0.075, 0.085, 0.05, 20).rotateX(Math.PI / 2), slotGeo = new THREE.BoxGeometry(0.1, 0.018, 0.02);
  const jackGeo = new THREE.TorusGeometry(0.135, 0.045, 12, 28), holeGeo = new THREE.CircleGeometry(0.1, 24);
  const lampGeo = new THREE.SphereGeometry(0.105, 24, 16), bezelGeo = new THREE.TorusGeometry(0.125, 0.03, 10, 28);
  const screws = (h, y) => { for (const x of [-1, 1]) for (const s of [-1, 1]) {
    const m = add(screwGeo, M.steel, x * (W / 2 - 0.17), y + s * (h / 2 - 0.24), 0.02, scene, false);
    add(slotGeo, M.dark, 0, 0, 0.026, m, false).rotation.z = x * 0.7 + s;
  } };
  const knob = (x, y, r, parent = scene, mat = M.knob) => {
    const g = new THREE.Group(); g.position.set(x, y, 0); parent.add(g);
    const skirt = add(new THREE.CylinderGeometry(r * 0.9, r * 1.12, 0.12, 40).rotateX(Math.PI / 2), M.steel, 0, 0, 0.06, g);
    skirt.receiveShadow = false;
    add(new THREE.CylinderGeometry(r * 0.74, r * 0.84, 0.36, 28).rotateX(Math.PI / 2), mat, 0, 0, 0.26, g);
    add(new THREE.BoxGeometry(0.04, r * 0.72, 0.02), M.cream, 0, r * 0.36, 0.445, g, false);
    return g;
  };

  /** Each step of Save as next version, as a piece of outboard. */
  const UNITS = [
    { name: 'Menu', sub: 'File > Save As...', plate: '#33424F', ink: INK, show: ['', 'File', 'Save As...'] },
    { name: 'Wait', sub: 'for the name field', plate: '#D9DEDC', ink: '#1A242C', show: ['', 'Waiting', 'It\u2019s open'] },
    { name: 'Read', sub: 'what the field says', plate: '#2F5E92', ink: '#F3F7FA', show: ['', 'Reading', 'Mix v12'] },
    { name: 'Next number', sub: 'v12 becomes v13', plate: '#1B2329', ink: INK, show: ['', 'Mix v12', 'Mix v13'] },
    { name: 'Type', sub: 'and read it back', plate: '#D9DEDC', ink: '#1A242C', show: ['', 'Mix v', 'Mix v13'] },
    { name: 'Click', sub: 'the Save button', plate: '#7A2F2A', ink: '#FBEFEA', show: ['', 'Save', 'Saved'] },
  ];
  const plateGeo = slab(W, H, 0.5, 0.05, 0.02), plateFace = face(W - 0.03, H - 0.03, 0.04);
  const screenGeo = face(2.06, 0.8, 0.07), frameGeo = slab(2.22, 0.96, 0.08, 0.1, 0.03);
  const units = UNITS.map((u, i) => {
    const y = unitY(i);
    add(plateGeo, std(u.plate, 0.5, 0.15), 0, y, 0);
    const art = surface(2048, 416, (g, w, h) => {
      const X = (x) => (x / W + 0.5) * w;
      g.fillStyle = u.plate; g.fillRect(0, 0, w, h);
      g.fillStyle = u.ink; g.textBaseline = 'alphabetic';
      g.font = font(COND, 76); g.fillText(u.name, X(-2.28), 196);
      g.globalAlpha = 0.78; g.font = font(COND, 42); g.fillText(u.sub, X(-2.28), 256);
      g.globalAlpha = 0.6; g.font = font(COND, 30); g.textAlign = 'center';
      g.fillText('in', X(-2.76), 48); g.fillText('out', X(-2.76), 398);
      if (u.name === 'Menu' || u.name === 'Next number') {
        g.globalAlpha = 0.75; g.strokeStyle = u.ink; g.lineWidth = 5;
        for (let k = 0; k <= 10; k++) {
          const a = Math.PI * (0.75 + k * 0.15), cx = X(2.42), cy = h / 2;
          g.beginPath(); g.moveTo(cx + Math.cos(a) * 142, cy + Math.sin(a) * 142); g.lineTo(cx + Math.cos(a) * 160, cy + Math.sin(a) * 160); g.stroke();
        }
      }
    });
    art.paint();
    add(plateFace, std('#ffffff', 0.55, 0.1, { map: art.t }), 0, y, 0.004, scene, false);
    screws(H, y);
    for (const s of [1, -1]) {
      add(jackGeo, M.steel, -2.76, y + s * 0.3, 0.03, scene, false);
      add(holeGeo, M.dark, -2.76, y + s * 0.3, 0.012, scene, false);
    }
    const lamp = add(lampGeo, std('#1c2226', 0.25, 0, { emissive: '#000000' }), -0.62, y, 0.04, scene, false);
    add(bezelGeo, M.steel, -0.62, y, 0.03, scene, false);
    add(frameGeo, M.dark, 0.66, y, 0.05);
    const screen = surface(618, 240, (g, w, h, text, color) => {
      g.fillStyle = '#080D10'; g.fillRect(0, 0, w, h);
      g.fillStyle = 'rgba(255,255,255,.025)'; for (let r = 0; r < h; r += 6) g.fillRect(0, r, w, 2);
      g.font = font(MONO, 100); g.fillStyle = color; g.textAlign = 'center'; g.textBaseline = 'middle';
      g.fillText(text, w / 2, h / 2 + 6, w - 40);
    });
    screen.paint('', TEAL);
    add(screenGeo, std('#040607', 0.18, 0, { emissive: '#ffffff', emissiveMap: screen.t, emissiveIntensity: 1.15 }), 0.66, y, 0.062, scene, false);

    // The control on the right: a different one for each job.
    const ctl = {};
    if (i === 0 || i === 3) ctl.knob = knob(2.42, y, 0.34);
    if (i === 1) {
      const dial = surface(420, 300, (g, w, h) => {
        g.fillStyle = '#F1E6C8'; g.fillRect(0, 0, w, h);
        g.strokeStyle = '#2a2117'; g.lineWidth = 5; g.beginPath(); g.arc(w / 2, 300, 200, Math.PI * 1.22, Math.PI * 1.78); g.stroke();
        for (let k = 0; k <= 6; k++) { const a = Math.PI * (1.22 + k * 0.0933); g.beginPath(); g.moveTo(w / 2 + Math.cos(a) * 200, 300 + Math.sin(a) * 200); g.lineTo(w / 2 + Math.cos(a) * 224, 300 + Math.sin(a) * 224); g.stroke(); }
        g.fillStyle = '#2a2117'; g.font = font(COND, 38); g.textAlign = 'center'; g.fillText('seconds', w / 2, 236);
        g.fillText('0', 48, 122); g.fillText('3', w - 48, 122);
      });
      dial.paint();
      add(slab(1.12, 0.94, 0.12, 0.08, 0.03), M.dark, 2.46, y, 0.07);
      add(face(1, 0.8, 0.05), std('#ffffff', 0.4, 0, { map: dial.t, emissive: '#ffffff', emissiveMap: dial.t, emissiveIntensity: 0.3 }), 2.46, y, 0.082, scene, false);
      ctl.needle = new THREE.Group(); ctl.needle.position.set(2.46, y - 0.36, 0.1); scene.add(ctl.needle);
      add(new THREE.BoxGeometry(0.018, 0.62, 0.008), std('#A8261C', 0.5), 0, 0.31, 0, ctl.needle, false);
    }
    if (i === 2) for (let k = 0; k < 3; k++) knob(2.36 + (k - 0.92) * 0.44, y, 0.155, scene, M.cream);
    if (i === 4) {
      ctl.caps = [];
      const cap = slab(0.27, 0.27, 0.16, 0.05, 0.03), mat = std('#26323B', 0.5);
      for (let r = 0; r < 3; r++) for (let c = 0; c < 4; c++) ctl.caps.push(add(cap, mat, 2 + c * 0.31, y + (1 - r) * 0.31, 0.14));
    }
    if (i === 5) {
      add(slab(1.12, 0.82, 0.1, 0.12, 0.03), M.steel, 2.44, y, 0.05);
      const cap = surface(384, 264, (g, w, h) => { g.fillStyle = '#F3F1EA'; g.fillRect(0, 0, w, h); g.fillStyle = '#1A242C'; g.font = font(COND, 104); g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText('Save', w / 2, h / 2 + 4); });
      cap.paint();
      ctl.button = new THREE.Group(); ctl.button.position.set(2.44, y, 0.24); scene.add(ctl.button);
      add(slab(0.96, 0.66, 0.24, 0.08, 0.03), M.cream, 0, 0, 0, ctl.button);
      ctl.buttonFace = std('#ffffff', 0.4, 0, { map: cap.t, emissive: AMBER, emissiveIntensity: 0 });
      add(face(0.9, 0.6, 0.06), ctl.buttonFace, 0, 0, 0.003, ctl.button, false);
    }
    return { lamp, screen, ctl, sig: '' };
  });

  // MARK: Patch cables. The light in each one is how far the signal has got.

  const cable = (points, color = '#1D272F') => {
    const u = { value: 0 }, mat = std(color, 0.5);
    mat.defines = { USE_UV: '' };
    mat.onBeforeCompile = (s) => {
      s.uniforms.uP = u; s.uniforms.uRun = { value: new THREE.Color(AMBER) }; s.uniforms.uOk = { value: new THREE.Color(TEAL) };
      s.fragmentShader = s.fragmentShader
        .replace('#include <common>', '#include <common>\nuniform float uP; uniform vec3 uRun, uOk;')
        .replace('#include <emissivemap_fragment>', `#include <emissivemap_fragment>
          float lit = step(vUv.x, uP) * step(0.001, uP);
          float head = lit * smoothstep(uP - 0.16, uP, vUv.x) * step(uP, 0.999);
          totalEmissiveRadiance += mix(uOk * 0.85, uRun * 2.2, head) * lit;`);
    };
    const curve = new THREE.CatmullRomCurve3(points.map((p) => new THREE.Vector3(...p)), false, 'centripetal');
    add(new THREE.TubeGeometry(curve, 90, 0.058, 12), mat);
    return u;
  };
  const plug = (y) => add(new THREE.CylinderGeometry(0.095, 0.095, 0.34, 20).rotateX(Math.PI / 2), M.knob, -2.76, y, 0.2);
  const lead = cable([[-1.6, -1.8, -0.75], [-2.7, -2.04, -0.5], [-3.15, -2.08, 0.6], [-2.9, -2.08, 2.2], [-3.15, -2.12, 3.3], [-3.3, -2.8, 3.5], [-3.4, -4.4, 2.6], [-3.1, -5.9, 1.3], [-2.76, unitY(0) + 0.45, 0.9], [-2.76, unitY(0) + 0.3, 0.3]]);
  const hops = units.map((_, i) => {
    const a = unitY(i) - 0.3, b = i < 5 ? unitY(i + 1) + 0.3 : LOG_Y + 1.42;
    plug(a); plug(unitY(i) + 0.3);
    return cable([[-2.76, a, 0.3], [-2.82, a - 0.08, 0.72], [-3.12, (a + b) / 2, 0.98], [-2.82, b + 0.08, 0.72], [-2.76, b, 0.3]]);
  });

  // MARK: Run log

  const LOGH = 3.7;
  add(slab(W, LOGH, 0.5, 0.05, 0.02), std('#26343F', 0.5, 0.15), 0, LOG_Y, 0);
  screws(LOGH, LOG_Y);
  add(jackGeo, M.steel, -2.76, LOG_Y + 1.42, 0.03, scene, false); plug(LOG_Y + 1.42);
  add(slab(5.1, 3.2, 0.14, 0.14, 0.04), M.dark, 0.32, LOG_Y, 0.09);
  const STEPS = ['File > Save As...', 'Wait for Save As:', 'Read Save As:', 'Next number', 'Type Mix v13', 'Click Save'];
  const log = surface(1536, 948, (g, w, h, mode, n) => {
    g.fillStyle = '#0B1115'; g.fillRect(0, 0, w, h);
    g.textBaseline = 'middle';
    g.fillStyle = INK; g.font = font(COND, 72); g.fillText('Save as next version', 64, 84);
    const failed = mode === 'fail';
    g.fillStyle = failed ? RED : TEAL; g.textAlign = 'right'; g.fillText(failed ? 'Stopped' : n >= 6 ? 'Done' : 'Running', w - 64, 84); g.textAlign = 'left';
    g.fillStyle = '#2C3945'; g.fillRect(64, 142, w - 128, 3);
    STEPS.forEach((s, i) => {
      const y = failed ? (i ? 440 + i * 84 : 212) : 212 + i * 118;
      const state = failed ? (i ? 'idle' : 'bad') : i < n ? 'ok' : 'idle';
      g.beginPath(); g.arc(88, y, 15, 0, 7); g.fillStyle = { ok: TEAL, bad: RED, idle: '#3A4853' }[state]; g.fill();
      if (i < 5 && !(failed && !i)) { g.fillStyle = state === 'ok' && i + 1 < n ? TEAL : '#2C3945'; g.fillRect(85, y + 24, 6, failed ? 36 : 70); }
      g.font = font(COND, 58); g.fillStyle = state === 'idle' ? '#6F7F8B' : INK; g.fillText(s, 140, y + 3);
    });
    if (failed) {
      g.fillStyle = '#3A1D1B'; g.beginPath(); g.roundRect(140, 268, w - 204, 156, 20); g.fill();
      g.fillStyle = '#FFC9BF'; g.font = font(COND, 54);
      g.fillText('It couldn\u2019t find the menu item', 176, 318); g.fillText('File > Save As....', 176, 380);
    }
  });
  add(face(4.9, 3.02, 0.08), std('#040607', 0.2, 0, { emissive: '#ffffff', emissiveMap: log.t, emissiveIntensity: 1.05 }), 0.32, LOG_Y, 0.102, scene, false);

  // MARK: Phone

  add(slab(13, 0.34, 3.6, 0.04, 0.03), M.wood, 0, PHONE_Y - 3.02, 1.5);
  const phone = new THREE.Group();
  phone.position.set(0, PHONE_Y, 0.4); phone.rotation.x = -0.1; scene.add(phone);
  add(slab(2.72, 5.62, 0.3, 0.42, 0.06), std('#9AA6AF', 0.3, 0.9), 0, 0, 0, phone);
  add(face(2.62, 5.52, 0.38), M.glass, 0, 0, 0.004, phone, false);
  const loader = new THREE.TextureLoader();
  const shots = ['phone-deck.png', 'phone-surface.png', 'phone-lists.png'].map((src, i) => {
    const t = loader.load(src, () => { dirty = true; });
    t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8;
    const mat = new THREE.MeshBasicMaterial({ map: t, transparent: true, opacity: i ? 0 : 1, toneMapped: false });
    const m = add(face(2.46, 5.32, 0.3), mat, 0, 0, 0.008 + i * 0.004, phone, false);
    m.receiveShadow = false; m.renderOrder = i;
    return mat;
  });

  // MARK: Poses. Where the camera looks at the start and end of each chapter, and how much of the scene must fit.

  const hot = keys[HOT].g.position;
  const POSES = {
    hero: [{ x: 0, y: -0.15, w: 5.3, h: 5, yaw: -0.5, pitch: 0.2, up: 0.225, room: 0.34 }, { x: 0, y: -0.05, w: 5.2, h: 4.6, yaw: -0.3, pitch: 0.12, up: 0.22, room: 0.4 }],
    apps: [{ x: 0, y: 0, w: 5.3, h: 4.6, yaw: 0.1, pitch: 0.04 }, { x: 0, y: 0, w: 5.3, h: 4.6, yaw: 0.26, pitch: 0.08 }],
    press: [{ x: hot.x + 0.35, y: hot.y + 0.15, w: 2.7, h: 2.3, yaw: 0.42, pitch: 0.3 }, { x: hot.x + 0.35, y: hot.y - 0.3, w: 3.4, h: 3, yaw: 0.3, pitch: 0.2 }],
    rack: [{ x: 0, y: unitY(0) - 0.3, w: 6.9, h: 3.6, yaw: -0.24, pitch: 0.06 }, { x: 0, y: unitY(5) + 0.2, w: 6.9, h: 3.6, yaw: 0.16, pitch: 0.06 }],
    log: [{ x: 0, y: LOG_Y, w: 6.9, h: 4.2, yaw: 0.12, pitch: 0.03 }, { x: 0.2, y: LOG_Y, w: 6, h: 3.8, yaw: -0.05, pitch: 0 }],
    phone: [{ x: 0, y: PHONE_Y - 0.1, w: 3.8, h: 6.3, yaw: -0.42, pitch: 0.08 }, { x: 0, y: PHONE_Y - 0.1, w: 3.7, h: 6.2, yaw: 0.3, pitch: 0.04 }],
  };
  const chapters = sections.map((el) => ({ el, name: el.dataset.ch, caps: [...el.querySelectorAll('[data-cap]')], on: -1 }));

  let vw = 1, vh = 1, wide = true, stops = [], shown = -1, dirty = true, last = 0;
  const pointer = { x: 0, y: 0, tx: 0, ty: 0 };

  function layout() {
    vw = canvas.clientWidth; vh = canvas.clientHeight; wide = vw / vh > 1.05;
    renderer.setPixelRatio(Math.min(devicePixelRatio || 1, wide ? 2 : 1.75));
    renderer.setSize(vw, vh, false);
    camera.aspect = vw / vh;
    stops = [];
    for (const c of chapters) {
      const topY = c.el.getBoundingClientRect().top + scrollY, run = Math.max(1, c.el.offsetHeight - innerHeight);
      c.top = topY; c.run = run;
      stops.push([topY, POSES[c.name][0]], [topY + run, POSES[c.name][1]]);
    }
    dirty = true;
  }

  const TAN = Math.tan((camera.fov / 2) * Math.PI / 180);
  function poseAt(y) {
    let i = 0;
    while (i < stops.length - 2 && y > stops[i + 1][0]) i++;
    const [a, A] = stops[i], [b, B] = stops[i + 1], raw = clamp((y - a) / Math.max(1, b - a));
    const t = i % 2 ? raw * raw * (3 - 2 * raw) : raw, p = {};
    for (const k of ['x', 'y', 'w', 'h', 'yaw', 'pitch']) p[k] = lerp(A[k], B[k], t);
    // On a tall window the words sit below: how far up the scene goes, and how much height it gets.
    p.up = lerp(A.up ?? 0.2, B.up ?? 0.2, t); p.room = lerp(A.room ?? 0.5, B.room ?? 0.5, t);
    return p;
  }

  const setCap = (c, n) => { if (c.on !== n) { c.on = n; c.caps.forEach((e, i) => e.classList.toggle('on', i === n)); } };

  function draw(y, still = false) {
    const P = {};
    for (const c of chapters) P[c.name] = clamp((y - c.top) / c.run);
    const by = Object.fromEntries(chapters.map((c) => [c.name, c]));

    // Camera: far enough back that the pose's box fits the part of the window the words leave free.
    const p = poseAt(y), fw = still ? 0.86 : wide ? 0.5 : 0.96, fh = wide ? 0.78 : p.room;
    const d = Math.max(p.h / (2 * TAN * fh), p.w / (2 * TAN * camera.aspect * fw));
    const yaw = p.yaw * (wide ? 1 : 0.6) + pointer.x * 0.05, pitch = p.pitch + pointer.y * 0.03;
    camera.position.set(p.x + Math.sin(yaw) * Math.cos(pitch) * d, p.y + Math.sin(pitch) * d, Math.cos(yaw) * Math.cos(pitch) * d);
    camera.lookAt(p.x, p.y, 0);
    camera.setViewOffset(vw, vh, wide && !still ? -vw * 0.225 : 0, wide ? 0 : vh * p.up, vw, vh);
    key.position.set(p.x - 6, p.y + 9, 13); key.target.position.set(p.x, p.y, 0);
    warm.position.set(p.x + 8, p.y + 5.5, 3.2); warm.target.position.set(p.x - 1, p.y - 2, -3);

    // Deck: keys sink, change and rise in a wave as the app in front changes.
    const swaps = [0.16, 0.46, 0.76];
    let now = 0;
    keys.forEach((k, i) => {
      let set = 0, sink = 0;
      swaps.forEach((a, n) => {
        const t = clamp((P.apps - a - k.delay * 0.09) / 0.07);
        if (t > 0.5) set = n + 1;
        if (t > 0 && t < 1) sink = Math.sin(t * Math.PI);
      });
      let map = faces[set][i], bright = 0.9 - sink * 0.88;
      if (i === HOT && (P.press > 0 || y > by.press.top - innerHeight * 0.5)) {
        const down = ramp(P.press, 0.34, 0.5) * (1 - ramp(P.press, 0.62, 0.78));
        sink = Math.max(sink, down);
        if (P.press > 0.44) { map = hotFace; bright = 1.05; }
        if (P.rack > 0.98) map = okFace;
      }
      k.g.position.z = 0.26 - sink * 0.2;
      if (k.mat.emissiveMap !== map) k.mat.emissiveMap = map;
      k.mat.emissiveIntensity = bright;
      if (i === 5) now = set;
    });
    glow.intensity = 6 * ramp(P.press, 0.4, 0.5);
    keys[HOT].mat.roughness = P.press > 0.44 ? 1 : 0.22; // so the glow doesn't glare on its own key
    setCap(by.apps, now === 3 ? 0 : now);
    lead.value = ramp(P.press, 0.62, 1) * 0.35 + clamp((y - by.press.top - by.press.run) / innerHeight) * 0.65;

    // Rack: one step after another.
    const run = P.rack * 6.15;
    units.forEach((u, i) => {
      const t = clamp(run - i), on = run > i && P.rack > 0, ok = t >= 0.62;
      const state = !on ? 0 : ok ? 2 : 1, spec = UNITS[i];
      let text = spec.show[state];
      if (i === 4 && state === 1) text = 'Mix v13'.slice(0, 1 + Math.floor((t / 0.62) * 7)) + '_';
      const sig = state + text;
      if (sig !== u.sig) {
        u.sig = sig;
        const c = ['#000000', AMBER, TEAL][state];
        u.lamp.material.emissive.set(c); u.lamp.material.emissiveIntensity = 2.2;
        u.screen.paint(text, state === 1 ? AMBER : TEAL);
      }
      const q = clamp(t / 0.62);
      if (u.ctl.knob) u.ctl.knob.rotation.z = lerp(2.2, i ? -0.9 : -0.4, ramp(q, 0, 0.9));
      if (u.ctl.needle) u.ctl.needle.rotation.z = lerp(0.88, 0.2, q) + (ok ? ramp(t, 0.62, 0.8) * 0.68 : 0);
      if (u.ctl.caps) u.ctl.caps.forEach((c, k) => { c.position.z = 0.14 - (state === 1 && Math.floor(q * 7) === (k * 5) % 7 ? 0.08 : 0); });
      if (u.ctl.button) { u.ctl.button.position.z = 0.24 - Math.sin(clamp((t - 0.3) / 0.45) * Math.PI) * 0.15; u.ctl.buttonFace.emissiveIntensity = t > 0.45 && t < 0.8 ? 0.7 : 0; }
      hops[i].value = clamp((run - i - 0.6) / 0.42);
    });
    setCap(by.rack, Math.min(5, Math.floor(run)));

    // Log: the run that worked, then the one that didn't.
    const fail = P.log > 0.5, n = fail ? 0 : Math.round(clamp((y - by.log.top + innerHeight * 0.4) / (by.log.run * 0.25 + innerHeight * 0.4)) * 6);
    const sig = fail ? 99 : n;
    if (sig !== shown) { shown = sig; log.paint(fail ? 'fail' : 'ok', n); }
    setCap(by.log, fail ? 1 : 0);

    // Phone: three real captures of the phone page.
    shots[1].opacity = ramp(P.phone, 0.3, 0.37); shots[2].opacity = ramp(P.phone, 0.64, 0.71);
    setCap(by.phone, P.phone > 0.675 ? 2 : P.phone > 0.335 ? 1 : 0);

    renderer.render(scene, camera);
  }

  // MARK: Loop. Follows the scroll with a little weight, and stops drawing when nothing moves.

  let at = scrollY;
  const endOf = () => stops.at(-1)[0] + innerHeight * 1.2;
  function tick(ms) {
    requestAnimationFrame(tick);
    const dt = Math.min(0.05, (ms - last) / 1000); last = ms;
    const goal = Math.min(scrollY, endOf());
    if (Math.abs(goal - at) > innerHeight * 4) at = goal - Math.sign(goal - at) * innerHeight;
    const k = 1 - Math.exp(-dt * 11), before = at, px = pointer.x, py = pointer.y;
    at += (goal - at) * k;
    if (Math.abs(goal - at) < 0.3) at = goal;
    pointer.x += (pointer.tx - pointer.x) * k * 0.4; pointer.y += (pointer.ty - pointer.y) * k * 0.4;
    const moved = at !== before || Math.abs(pointer.x - px) + Math.abs(pointer.y - py) > 0.0004;
    if ((moved || dirty) && scrollY < endOf()) { dirty = false; draw(at); }
  }

  new ResizeObserver(layout).observe(canvas);
  new ResizeObserver(layout).observe(document.body);
  if (matchMedia('(hover:hover) and (pointer:fine)').matches) addEventListener('pointermove', (e) => {
    pointer.tx = (e.clientX / vw - 0.5) * 2; pointer.ty = (e.clientY / vh - 0.5) * 2;
  }, { passive: true });
  canvas.addEventListener('webglcontextlost', () => root.classList.remove('live'));
  layout();
  draw(at);
  canvas.classList.add('ready');
  requestAnimationFrame(tick);
  // For scripts/story-stills.mjs: draw one scroll position at once, centred for a still picture if asked.
  window.sonicflowStory = { drawAt(y, still) { layout(); at = y; dirty = false; draw(y, still); }, chapters };
}

if (root.classList.contains('live')) {
  const fonts = Promise.all([document.fonts.load("600 40px 'IBM Plex Sans Condensed'"), document.fonts.load("500 40px 'IBM Plex Mono'")]);
  Promise.race([fonts, new Promise((r) => setTimeout(r, 1500))]).then(start).catch((e) => { console.warn('The 3D story is off:', e.message); root.classList.remove('live'); });
}
