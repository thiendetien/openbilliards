// Copyright (c) 2026 Bida Sim fork authors.

// fpsmeter.js — a small on-screen frame meter for testing on real phones.
// Turned on by `?fps=1` (remembered in localStorage 'bida.fps'; `?fps=0`
// turns it off). Loaded only then, by quality.js. Counts DELIVERED frames
// (the machine's 'frame' hook), so an idle-gated table reads ~15 fps at rest
// — that is the render-on-demand gate working, not a slow device.
export function installFpsMeter({ machine, quality }) {
  const el = document.createElement('div');
  el.id = 'bida-fps';
  el.style.cssText = 'position:fixed;left:6px;top:6px;z-index:99999;pointer-events:none;'
    + 'font:12px/1.35 ui-monospace,Consolas,monospace;color:#d8ffd8;background:rgba(0,0,0,.6);'
    + 'padding:4px 6px;border-radius:4px;white-space:pre';
  document.body.appendChild(el);

  const gaps = [];
  let last = null, frames = 0, windowStart = performance.now();
  machine.on('frame', () => {
    const now = performance.now();
    if (last !== null) { gaps.push(now - last); if (gaps.length > 120) gaps.shift(); }
    last = now;
    frames += 1;
  });
  setInterval(() => {
    const now = performance.now();
    const fps = (frames * 1000) / (now - windowStart);
    frames = 0; windowStart = now;
    const s = [...gaps].sort((a, b) => a - b);
    const pct = (p) => (s.length ? s[Math.min(s.length - 1, Math.floor(s.length * p))].toFixed(1) : '-');
    const q = quality?.get?.();
    el.textContent = `${fps.toFixed(0)} fps  p50 ${pct(0.5)} ms  p95 ${pct(0.95)} ms`
      + (q ? `\n${q.tier}${q.choice === 'auto' ? ' (auto)' : ''}  ×${q.ratio}  msaa ${q.msaa}` : '');
  }, 500);
  return el;
}
