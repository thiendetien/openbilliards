#!/usr/bin/env node

// Copyright (c) Meta Platforms, Inc. and affiliates.

// The descriptor and direct-coverage contracts fail on a tree without the
// fitted nominal-WPA floor provider or its directly indexed bed.
import {test, after} from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import {isDeepStrictEqual} from 'node:util';
import {ROOT, installSources, functionSource} from './lib/cue-contract-source.mjs';
import {readSContract, judgeSDescriptors, S_ID} from './lib/wpa-spec-floor-contract.mjs';
import {check as checkCoverage} from './lib/wpa-spec-direct-coverage.mjs';
import {buildTransportInputs} from './ghcn8/cpu_table_inputs.mjs';

const replaceOnce = (text, from, to) => {
  assert.equal(text.split(from).length, 2, 'one submitted-source plant site');
  return text.replace(from, () => to);
};
const inFunction = (text, name, from, to) => {
  const body = functionSource(text, name);
  return text.replace(body, () => replaceOnce(body, from, to));
};
const sources = installSources({extraPlants: {
  s_without_floor: text => inFunction(text, 'railGeometryFor',
    "id === 'wpa_spec_9ft'", "false && id === 'wpa_spec_9ft'"),
  s_without_capability: text => replaceOnce(text, 'wpaSpecGeometryFloor: true', 'wpaSpecGeometryFloor: false'),
  s_both_providers_without_ring: text => inFunction(text, 'railGeometryFor',
    'g.mouths.ring = { corner: pack(rc), side: pack(rs) };', 'g.mouths.ring = null;'),
}});
let contract, candidate, built, coverageData, coverageFailure;
const readCandidate = async () => candidate ??= await sources.load('candidate');
const readContract = async () => contract ??= await readSContract(await readCandidate());

test('S contract: accepted descriptor and prepared/fresh identity', async () => {
  const result = await readContract();
  assert.equal(result.pass, true, `S_CONTRACT:${JSON.stringify(result.failures)}`);
});

for (const [name, cause] of [
  ['s_without_floor', 'DESCRIPTOR_PIN'],
  ['s_without_capability', 'S_CAPABILITY:wpaSpecGeometryFloor'],
  ['s_both_providers_without_ring', 'JOIN_BANDS'],
]) test(`S source control: ${name}`, async () => {
  assert.equal((await readContract()).pass, true, 'positive S contract is required before its plant');
  const result = await readSContract(await sources.load(name));
  assert.equal(result.pass, false);
  assert(result.failures.some(x => x.includes(cause)), JSON.stringify(result.failures));
});

test('S descriptor controls reject a changed preparation and JSON-ambiguous values', async t => {
  assert.equal((await readContract()).pass, true);
  const v = await readCandidate(), g = v.api.railGeomFor(S_ID);
  const positive = {before: structuredClone(g), fresh: structuredClone(g),
    render: structuredClone(g), prepared: structuredClone(g)};
  assert.equal(judgeSDescriptors(positive).pass, true, 'unmutated descriptor control');
  for (const [name, mutate, cause] of [
    ['prepared-only drift', x => { x.prepared.L += 1e-6; }, 'EXACT_FRESH_IDENTITY'],
    ['coordinated drift', x => { for (const v of Object.values(x)) v.L += 1e-6; }, 'DESCRIPTOR_PIN'],
    ['omitted own undefined key', x => { for (const v of Object.values(x)) delete v.mouths.ring.corner.joinDepth; }, 'JOIN_DEPTH'],
    ['negative zero', x => { for (const v of Object.values(x)) v.L = -0; }, 'NUMBER'],
    ['NaN', x => { for (const v of Object.values(x)) v.mouths.ring.corner.bevelMinW = NaN; }, 'NUMBER'],
    ['Infinity outside admitted paths', x => { for (const v of Object.values(x)) v.L = Infinity; }, 'INFINITY'],
    ['negative Infinity', x => { for (const v of Object.values(x)) v.L = -Infinity; }, 'NUMBER'],
    ['undeclared undefined', x => { for (const v of Object.values(x)) v.extra = undefined; }, 'UNDECLARED_UNDEFINED'],
    ['sparse array', x => { for (const v of Object.values(x)) v.extra = new Array(1); }, 'ARRAY_KEYS'],
    ['extra array key', x => { for (const v of Object.values(x)) { v.extra = []; v.extra.named = 1; } }, 'ARRAY_KEYS'],
    ['non-plain object', x => { for (const v of Object.values(x)) v.extra = Object.create(null); }, 'OBJECT'],
    ['symbol own key', x => { for (const v of Object.values(x)) v[Symbol('extra')] = 1; }, 'OBJECT'],
    ['non-enumerable own key', x => { for (const v of Object.values(x)) Object.defineProperty(v, 'extra', {value: 1}); }, 'OBJECT'],
    ['function value', x => { for (const v of Object.values(x)) v.extra = () => 1; }, 'TYPE'],
    ['symbol value', x => { for (const v of Object.values(x)) v.extra = Symbol('extra'); }, 'TYPE'],
  ]) {
    const value = structuredClone(positive); mutate(value);
    const result = judgeSDescriptors(value);
    assert.equal(result.pass, false, name);
    assert(result.failures.some(x => x.includes(cause)), `${name}:${JSON.stringify(result.failures)}`);
    // The named encoding/identity cause is required even when the digest also changes.
    t.diagnostic(JSON.stringify({control: name, required_cause: cause,
      descriptor_pin_also_fired: result.failures.some(x => x.includes('DESCRIPTOR_PIN'))}));
  }
});

test('S contract leaves the existing non-S descriptors exact', async () => {
  const main = await sources.load('main'), v = await readCandidate();
  const ids = [...new Set([...Object.keys(main.table.TABLE_SPECS), ...Object.keys(v.table.TABLE_SPECS)])];
  for (const id of [...ids.filter(id => id !== S_ID), undefined]) {
    assert(isDeepStrictEqual(main.api.railGeomFor(id), v.api.railGeomFor(id)), String(id));
  }
});

function disposeCoverage() {
  const old = built; built = null; coverageData = null;
  old?.group.traverse(o => {
    o.geometry?.dispose();
    for (const m of (Array.isArray(o.material) ? o.material : [o.material])) m?.dispose();
  });
}

const coveragePins = JSON.parse(fs.readFileSync(new URL('./fixtures/wpa-spec-direct-index-maps.json', import.meta.url)));
function mappedReturn(m, position) {
  const pin = coveragePins.returns.filter(r => r.name === m.name);
  assert.equal(pin.length, 1, m.name);
  const p = pin[0], map = new Map(p.local_to_source), local = m.geometry.attributes.position;
  assert.equal(position.count, p.before_vertices); assert.equal(local.count, p.after_vertices);
  assert.equal(m.geometry.index.count, p.indices); assert.equal(map.size, local.count);
  assert.equal(new Set(map.values()).size, local.count, 'bijective original namespace');
  let positionBitsEqual = true;
  for (let i = 0; i < local.count; i++) {
    const original = map.get(i); assert(Number.isInteger(original) && original >= 0 && original < position.count);
    for (const get of ['getX', 'getY', 'getZ']) {
      const equal = Object.is(local[get](i), position[get](original)); positionBitsEqual &&= equal;
      assert(equal, `S_JOIN_POSITION_BITS:${m.name}:${i}:${get}`);
    }
  }
  const index = Array.from(m.geometry.index.array, i => {
    assert(map.has(i), `S_INDEX_OUTSIDE_MAP:${m.name}:${i}`); return map.get(i);
  });
  return {name: m.name, index, position_bits_equal: positionBitsEqual};
}

async function dataForCoverage() {
  if (coverageFailure) throw coverageFailure;
  if (coverageData) return coverageData;
  try {
    built = await buildTransportInputs({root: ROOT, tableId: S_ID, settle: true});
    const all = []; built.group.traverse(o => { if (o.isMesh) all.push(o); });
    const bed = all.find(m => m.name === 'wpa-spec-bed-cloth');
    assert(bed, 'S_DIRECT_BED_ABSENT');
    const returns = all.filter(m => m.name.startsWith('wpa-spec-falllip-'));
    const collars = all.filter(m => m.name.startsWith('wpa-spec-bootcollar-'));
    assert.equal(returns.length, 6); assert.equal(collars.length, 6);
    const position = bed.geometry.attributes.position;
    const collarsSharePosition = collars.every(m => m.geometry.attributes.position === position);
    assert(collarsSharePosition, 'S_COLLAR_POSITION_NAMESPACE');
    assert.equal(coveragePins.returns.length, 6);
    const mapped = returns.map(m => mappedReturn(m, position));
    const mesh = m => ({name: m.name, index: Array.from(m.geometry.index.array)});
    coverageData = {positions: Array.from({length: position.count}, (_, i) => [position.getX(i), position.getY(i), position.getZ(i)]),
      bed: mesh(bed), returns: mapped, collars: collars.map(mesh),
      expected: JSON.parse(JSON.stringify(bed.geometry.userData.wpaSpecDirect)),
      // Original namespace established by collar identity and checked compact maps.
      shared_position_attribute: collarsSharePosition && mapped.every(m => m.position_bits_equal)};
    return coverageData;
  } catch (error) {
    coverageFailure = error; disposeCoverage(); throw error;
  }
}

test('S construction: direct coverage', async () => {
  try {
    const report = checkCoverage(await dataForCoverage());
    assert.equal(report.pass, true, `S_COVERAGE:${JSON.stringify(report.failures)}`);
  } catch (error) {
    coverageFailure = error; disposeCoverage(); throw error;
  }
});

test('S coverage controls reject position-bit drift, a missing triangle and a split return join', async t => {
  try {
    const data = await dataForCoverage(); assert.equal(checkCoverage(data).pass, true);
    const bed = built.group.getObjectByName('wpa-spec-bed-cloth');
    const originalReturn = built.group.getObjectByName(coveragePins.returns[0].name); assert(originalReturn);
    const local = originalReturn.geometry.attributes.position.clone();
    assert.equal(Object.prototype.toString.call(local.array), '[object Float32Array]');
    const component = local.array.findIndex(v => Number.isFinite(v) && v !== 0); assert(component >= 0);
    const bits = new Uint32Array(local.array.buffer, local.array.byteOffset, local.array.length);
    const oldValue = local.array[component], oldBits = bits[component];
    bits[component] += oldValue > 0 ? 1 : -1;
    assert(Number.isFinite(local.array[component]) && !Object.is(local.array[component], oldValue));
    assert.equal(Math.abs(bits[component] - oldBits), 1, 'exactly one Float32 ULP');
    const changed = {name: originalReturn.name, geometry: {
      attributes: {position: local}, index: originalReturn.geometry.index}};
    assert.throws(() => mappedReturn(changed, bed.geometry.attributes.position),
      {name: 'AssertionError', message: /S_JOIN_POSITION_BITS:/});
    t.diagnostic(JSON.stringify({control: 'S_JOIN_POSITION_BITS', mesh: changed.name, component,
      before_bits: oldBits, after_bits: bits[component], before: oldValue, after: local.array[component]}));
    const unverified = structuredClone(data); unverified.shared_position_attribute = false;
    const namespace = checkCoverage(unverified); assert.equal(namespace.pass, false);
    assert(namespace.failures.some(r => r.code === 'POSITION_NAMESPACE'));
    const missing = structuredClone(data); missing.bed.index.splice(0, 3);
    const a = checkCoverage(missing); assert.equal(a.pass, false);
    assert(a.failures.some(r => r.code === 'BED_AREA_IDENTITY'));
    const split = structuredClone(data), original = split.expected.loops[0].ids[0];
    const duplicate = split.positions.length; split.positions.push(split.positions[original].slice());
    const lip = split.returns.find(r => r.index.includes(original)); assert(lip);
    lip.index = lip.index.map(i => i === original ? duplicate : i);
    const b = checkCoverage(split); assert.equal(b.pass, false);
    assert(b.failures.some(r => r.code === 'BED_RETURN_SHARED_INDEX'));
  } catch (error) {
    coverageFailure = error; disposeCoverage(); throw error;
  }
});

after(disposeCoverage);
