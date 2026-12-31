// An answer to every press, on every page: whatever is pressed dips and springs back, and a key then runs and shows
// how it went, the way a Stream Deck does in the app. The looks are in styles.css. Nothing on the site needs this to work.
document.addEventListener('pointerdown', (e) => tap(e.target), { passive: true });
document.addEventListener('keydown', (e) => { if (!e.repeat && (e.key === 'Enter' || (e.key === ' ' && !e.target.matches('a,textarea')))) tap(e.target); });
function tap(from) {
  const el = from.closest?.('a,button,summary,label,.dk');
  if (!el || el.matches('label[for=src]')) return;
  el.classList.remove('tapped'); void el.offsetWidth; el.classList.add('tapped');
}
document.addEventListener('animationend', (e) => { if (e.animationName === 'tap' || e.animationName === 'lit') e.target.classList.remove('tapped'); });

const runs = new WeakMap();
/** Runs a key: an amber light round it for `ms`, then a green check, or a red cross and a shake. */
function runKey(key, ms, ok, ended = () => {}) {
  clearTimeout(runs.get(key));
  key.classList.remove('flash-ok', 'flash-er');
  key.classList.add('running');
  runs.set(key, setTimeout(() => {
    key.classList.remove('running'); key.classList.add(ok ? 'flash-ok' : 'flash-er');
    ended();
    runs.set(key, setTimeout(() => key.classList.remove('flash-ok', 'flash-er'), 1700));
  }, ms));
}
for (const deck of document.querySelectorAll('[data-try]')) {
  const told = deck.parentElement.querySelector('[role=status]');
  deck.addEventListener('click', (e) => {
    const key = e.target.closest('button');
    if (!key) return;
    const why = key.dataset.why, name = key.textContent.trim();
    runKey(key, 1100, !why, () => { told.textContent = why ? `${name} stopped. ${why}` : `${name}: done.`; });
  });
}
