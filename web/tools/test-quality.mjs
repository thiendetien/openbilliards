// Copyright (c) 2026 Bida Sim fork authors.

// test-quality.mjs — node unit gate for app/quality.js pure rules (no browser):
//   node web/tools/test-quality.mjs
import { autoTierFor, pixelRatioFor } from '../app/quality.js';
const cases = [
  [{ gpu: 'ANGLE (Google, Vulkan 1.3.0 (SwiftShader Device))' }, 8, 'low'],
  [{ coarse: true, memoryGB: 4 }, 8, 'low'],
  [{ coarse: true, memoryGB: 8 }, 8, 'medium'],
  [{ userAgent: 'Mozilla/5.0 (Linux; Android 14) Mobile' }, 4, 'low'],
  [{ platform: 'MacIntel', touchPoints: 5, memoryGB: 8 }, 8, 'medium'],
  [{ memoryGB: 8, webgl2: true, floatBuffers: true }, 8, 'high'],
  [{ memoryGB: 2 }, 8, 'medium'],
  [{ webgl2: false }, 8, 'low'],
];
let ok = true;
for (const [f, c, want] of cases) { const got = autoTierFor(f, c).tier; if (got !== want) { ok = false; console.log('FAIL', f, got, want); } }
const pr = [
  ['low', 3, 844, 390, 1], ['medium', 3, 844, 390, 1.5], ['high', 3, 844, 390, 2],
  ['low', 2, 1280, 800, Math.round(Math.sqrt(1e6 / (1280 * 800)) * 100) / 100],
  ['high', 1, 1920, 1080, 1], ['medium', 2, 1920, 1080, Math.round(Math.sqrt(2.2e6 / (1920 * 1080)) * 100) / 100],
];
for (const [t, d, w, h, want] of pr) { const got = pixelRatioFor(t, d, w, h); if (got !== want) { ok = false; console.log('FAIL ratio', t, d, w, h, got, want); } }
console.log(ok ? 'quality pure tests: OK' : 'quality pure tests: FAILED');
if (!ok) process.exitCode = 1;
