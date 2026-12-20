// Copyright (c) 2026 Bida Sim fork authors.

// quality.js — graphics quality tiers (Thấp / Vừa / Cao) for phones and weak
// GPUs. A leaf module: main.js reaches it through one guarded dynamic import
// (the cache-poison contract — a missing copy leaves today's rendering), and
// settings.js only reads/writes it through window.__quality.
//
// What a tier changes (all through knobs the app already exposes — the same
// ones __test.renderQuality drives; no shader or scene module is touched):
//   pixel ratio  renderer + composer ratio = min(devicePixelRatio, cap), and a
//                pixel budget so big tablets do not render 4 MP at ratio 1
//   msaa         sample count of the composer's half-float render targets
//   bloom        forced to 0 on low (the bloom pass skips itself at strength 0,
//                and its `enabled` flag stays as is, so the composer's buffer
//                swap parity — which previewink samples — is unchanged)
// `high` is exactly the shipped behaviour (ratio ≤ 2, 4× MSAA, bloom as the
// look sets it).
//
// Choice: 'auto' (default) or a fixed tier, stored under localStorage
// 'bida.quality'. Auto picks from device facts (scene/club/tiers.js
// deviceFacts — the repo's one device sniffer) and then watches the pace of
// ball playback: a device that cannot hold it steps down one tier and the
// learned tier is remembered for the next boot ('bida.quality.learned').
// Auto never steps up on its own.
import { deviceFacts } from '../scene/club/tiers.js';

export const TIER_IDS = Object.freeze(['low', 'medium', 'high']);
export const CHOICES = Object.freeze(['auto', ...TIER_IDS]);

export const TIERS = Object.freeze({
  low: Object.freeze({ ratioCap: 1, maxPixels: 1.0e6, msaa: 0, bloom: false }),
  medium: Object.freeze({ ratioCap: 1.5, maxPixels: 2.2e6, msaa: 2, bloom: true }),
  high: Object.freeze({ ratioCap: 2, maxPixels: Infinity, msaa: 4, bloom: true }),
});

const KEY_CHOICE = 'bida.quality';
const KEY_LEARNED = 'bida.quality.learned';

// Pace watchdog (auto only): frame intervals while balls are rolling.
export const PACE = Object.freeze({
  SAMPLES: 90,        // intervals collected before a verdict
  MAX_GAP_MS: 250,    // a longer interval is a hitch/tab switch, not pace: dropped
  MEDIAN_MS: 28,      // slower median than this (~36 fps) → step down
  P90_MS: 45,         // or a 90th percentile slower than this (~22 fps)
});

const SOFTWARE_GL = /swiftshader|llvmpipe|softpipe|software|basic render|lavapipe/i;
const TOUCH_OS = /android|iphone|ipad|ipod|mobile/i;

/** Auto tier from device facts. Pure (node-testable). */
export function autoTierFor(facts = {}, cores = null) {
  if (typeof facts.gpu === 'string' && SOFTWARE_GL.test(facts.gpu)) return { tier: 'low', why: 'software renderer' };
  if (facts.webgl2 === false || facts.floatBuffers === false) return { tier: 'low', why: 'no WebGL2 / float buffers' };
  const touch = facts.coarse === true
    || (typeof facts.userAgent === 'string' && TOUCH_OS.test(facts.userAgent))
    || (typeof facts.platform === 'string' && /^mac/i.test(facts.platform) && facts.touchPoints > 1);
  const smallMem = Number.isFinite(facts.memoryGB) && facts.memoryGB <= 4;
  const fewCores = Number.isFinite(cores) && cores <= 4;
  if (touch) {
    if (smallMem || fewCores) return { tier: 'low', why: 'phone/tablet with ≤4 GB or ≤4 cores' };
    return { tier: 'medium', why: 'phone/tablet' };
  }
  if (smallMem) return { tier: 'medium', why: 'desktop with ≤4 GB' };
  return { tier: 'high', why: 'desktop' };
}

/** The ratio to render at for a tier, a device ratio and a CSS viewport. Pure. */
export function pixelRatioFor(tier, dpr, cssW, cssH) {
  const k = TIERS[tier] ?? TIERS.high;
  let r = Math.min(dpr || 1, k.ratioCap);
  const css = Math.max(1, cssW * cssH);
  if (Number.isFinite(k.maxPixels) && css * r * r > k.maxPixels) r = Math.sqrt(k.maxPixels / css);
  return Math.max(0.5, Math.round(r * 100) / 100);
}

const lower = (tier) => TIER_IDS[Math.max(0, TIER_IDS.indexOf(tier) - 1)];

function read(key) { try { return localStorage.getItem(key); } catch { return null; } }
function write(key, v) { try { if (v == null) localStorage.removeItem(key); else localStorage.setItem(key, v); } catch { /* storage off */ } }

export function installQuality({ renderer, composer, machine }) {
  if (!renderer || !composer?.__obCine) return null;
  const facts = deviceFacts({ renderer });
  const cores = Number.isFinite(navigator.hardwareConcurrency) ? navigator.hardwareConcurrency : null;
  const detected = autoTierFor(facts, cores);

  let choice = CHOICES.includes(read(KEY_CHOICE)) ? read(KEY_CHOICE) : 'auto';
  // ?quality=low|medium|high|auto: a session override for testing (not stored)
  const forced = new URLSearchParams(location.search).get('quality');
  if (CHOICES.includes(forced)) choice = forced;
  let learned = TIER_IDS.includes(read(KEY_LEARNED)) ? read(KEY_LEARNED) : null;
  // a learned tier only ever lowers the detected one
  const autoTier = () => (learned && TIER_IDS.indexOf(learned) < TIER_IDS.indexOf(detected.tier) ? learned : detected.tier);
  const active = () => (choice === 'auto' ? autoTier() : choice);

  // bloom: wrap the pass's strength register (postfx.js already turns the
  // property into a request register; we gate its read the same way)
  const bloom = composer.__obCine.bloom;
  let bloomOff = false;
  const desc = bloom && Object.getOwnPropertyDescriptor(bloom, 'strength');
  if (desc?.get && desc?.set) {
    Object.defineProperty(bloom, 'strength', {
      configurable: true,
      get() { return bloomOff ? 0 : desc.get.call(bloom); },
      set(v) { desc.set.call(bloom, v); },
    });
  }

  let applied = null;
  function apply() {
    const tier = active();
    const k = TIERS[tier];
    const ratio = pixelRatioFor(tier, window.devicePixelRatio, window.innerWidth, window.innerHeight);
    if (renderer.getPixelRatio() !== ratio) {
      renderer.setPixelRatio(ratio);
      composer.setPixelRatio(ratio);
    }
    if (applied?.msaa !== k.msaa) {
      for (const rt of [composer.renderTarget1, composer.renderTarget2]) {
        if (rt && rt.samples !== k.msaa) { rt.samples = k.msaa; rt.dispose(); } // re-created on next use
      }
    }
    bloomOff = !k.bloom;
    const changed = applied?.tier !== tier || applied?.ratio !== ratio;
    applied = { tier, ratio, msaa: k.msaa, bloom: k.bloom };
    if (changed) window.dispatchEvent(new CustomEvent('bida:quality', { detail: state() }));
    return applied;
  }

  // ---- pace watchdog (auto only, during ball playback)
  const gaps = [];
  let lastT = null;
  let lastPace = null;
  machine?.on?.('frame', () => {
    const now = performance.now();
    const rolling = machine.is?.('PLAYBACK') === true;
    if (!rolling || choice !== 'auto') { lastT = null; return; }
    if (lastT !== null) {
      const g = now - lastT;
      if (g <= PACE.MAX_GAP_MS) gaps.push(g);
    }
    lastT = now;
    if (gaps.length < PACE.SAMPLES) return;
    const s = gaps.splice(0).sort((a, b) => a - b);
    const median = s[s.length >> 1], p90 = s[Math.floor(s.length * 0.9)];
    const tier = active();
    if ((median > PACE.MEDIAN_MS || p90 > PACE.P90_MS) && tier !== 'low') {
      learned = lower(tier);
      write(KEY_LEARNED, learned);
      lastPace = { median, p90, from: tier, to: learned };
      apply();
    } else lastPace = { median, p90, from: tier, to: null };
  });

  window.addEventListener('resize', () => apply());

  function state() {
    return { choice, tier: active(), detected: detected.tier, why: detected.why, learned,
      ratio: applied?.ratio ?? renderer.getPixelRatio(), msaa: applied?.msaa, bloom: applied?.bloom,
      pace: lastPace, gpu: facts.gpu };
  }

  const api = {
    get: state,
    /** 'auto' | 'low' | 'medium' | 'high'. Picking a tier by hand forgets the learned one. */
    set(next) {
      if (!CHOICES.includes(next)) return state();
      choice = next;
      write(KEY_CHOICE, next === 'auto' ? null : next);
      if (next !== 'auto') { learned = null; write(KEY_LEARNED, null); }
      apply();
      window.dispatchEvent(new CustomEvent('bida:quality', { detail: state() }));
      return state();
    },
  };
  window.__quality = api;
  apply();

  // ?fps=1 / ?fps=0: on-screen frame meter for device testing (remembered)
  const fpsQ = new URLSearchParams(location.search).get('fps');
  if (fpsQ === '1' || fpsQ === '0') write('bida.fps', fpsQ === '1' ? '1' : null);
  if (read('bida.fps') === '1' && machine) {
    import('./fpsmeter.js').then((m) => m.installFpsMeter?.({ machine, quality: api })).catch(() => {});
  }
  return api;
}
