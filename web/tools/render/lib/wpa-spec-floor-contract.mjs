// Copyright (c) Meta Platforms, Inc. and affiliates.

// The nominal-WPA descriptor is pinned independently of the provider under test.
// Other table IDs stay under check-cue-aim-floor's historical exact assertion.
import fs from 'node:fs';
import {createHash} from 'node:crypto';
import {isDeepStrictEqual} from 'node:util';

export const S_ID = 'wpa_spec_9ft';
export const S_REFERENCE = JSON.parse(fs.readFileSync(
  new URL('../fixtures/wpa-spec-floor-reference.json', import.meta.url), 'utf8'));
const sha = value => createHash('sha256').update(JSON.stringify(value)).digest('hex');
const undefinedPaths = new Set(['$.mouths.ring.corner.joinDepth', '$.mouths.ring.side.joinDepth']);

// The recorded hash uses JSON. Admit only its unambiguous value domain:
// no -0/NaN, omitted keys, sparse arrays, or arbitrary non-finite numbers.
// The fitted-U provider deliberately owns two undefined joinDepth properties.
// bevelMinW is +Infinity only for a profile with no bevel at any station.
function encodingErrors(value, path = '$', errors = []) {
  if (value === undefined) {
    if (!undefinedPaths.has(path)) errors.push(path + ':UNDECLARED_UNDEFINED');
  } else if (typeof value === 'number') {
    if (Object.is(value, -0) || Number.isNaN(value) || value === -Infinity) errors.push(path + ':NUMBER');
    if (value === Infinity && !/^\$\.mouths\.ring\.(corner|side)\.bevelMinW$/.test(path)) errors.push(path + ':INFINITY');
  } else if (Array.isArray(value)) {
    if (Object.keys(value).join(',') !== Array.from({length: value.length}, (_, i) => String(i)).join(',')) errors.push(path + ':ARRAY_KEYS');
    for (let i = 0; i < value.length; i++) encodingErrors(value[i], `${path}[${i}]`, errors);
  } else if (value !== null && typeof value === 'object') {
    if (Object.getPrototypeOf(value) !== Object.prototype || Reflect.ownKeys(value).length !== Object.keys(value).length) errors.push(path + ':OBJECT');
    for (const [key, child] of Object.entries(value)) encodingErrors(child, path + '.' + key, errors);
  } else if (!['string', 'boolean'].includes(typeof value) && value !== null) errors.push(path + ':TYPE');
  return errors;
}

export function judgeSDescriptors({before, fresh, render, prepared}) {
  const failures = [], digests = {};
  for (const [name, geometry] of Object.entries({before, fresh, render, prepared})) {
    if (!geometry || typeof geometry !== 'object') { failures.push(`${name}:ABSENT`); continue; }
    failures.push(...encodingErrors(geometry).map(x => `${name}:${x}`));
    for (const kind of ['corner', 'side']) {
      const ring = geometry.mouths?.ring?.[kind];
      if (!ring || !Object.hasOwn(ring, 'joinDepth') || ring.joinDepth !== undefined) failures.push(`${name}:${kind}:JOIN_DEPTH`);
      if (!Array.isArray(ring?.joinBands) || ring.joinBands.length === 0) failures.push(`${name}:${kind}:JOIN_BANDS`);
      if (typeof ring?.bevelMinW !== 'number' || (ring.bevelMinW === Infinity && ring.joinBands?.some(b => b.bevel))) failures.push(`${name}:${kind}:BEVEL_MIN`);
    }
    digests[name] = sha(geometry);
    if (digests[name] !== S_REFERENCE.descriptor_sha256) failures.push(`${name}:DESCRIPTOR_PIN`);
  }
  for (const [name, geometry] of Object.entries({before, render, prepared})) {
    if (!isDeepStrictEqual(fresh, geometry)) failures.push(`${name}:EXACT_FRESH_IDENTITY`);
  }
  return {pass: failures.length === 0, failures, descriptor_sha256: digests,
    expected_sha256: S_REFERENCE.descriptor_sha256, comparison: 'Pinned JSON descriptor in the declared lossless domain; exact prepared/fresh/render identity'};
}

export async function readSContract(variant) {
  const {api, table} = variant, failures = [];
  const spec = table.TABLE_SPECS?.[S_ID];
  if (!spec || spec.render?.pocketStyle !== 'wpa-spec-fitted' || spec.render?.pocketAssembly !== 'canonical-jaws') failures.push('S_STYLE');
  for (const name of ['mouthCollarProfileJoin', 'mouthCollarLocalJoin', 'mouthCollarRenderOnly', 'wpaSpecGeometryFloor']) {
    if (api.CUE_CLEARANCE_CAPS?.[name] !== true) failures.push(`S_CAPABILITY:${name}`);
  }
  if (typeof table.buildTable?.prepare !== 'function' || typeof api.prepareRailConstraintGeom !== 'function') failures.push('S_PREPARE_CAPABILITY');
  let descriptors = null;
  try {
    const before = structuredClone(api.railGeomFor(S_ID));
    await table.buildTable.prepare(S_ID);
    const prepared = api.prepareRailConstraintGeom(S_ID);
    descriptors = judgeSDescriptors({before, prepared, fresh: api.railGeomFor(S_ID), render: api.renderRailGeomFor(S_ID)});
    failures.push(...descriptors.failures);
  } catch (error) { failures.push(`S_PREPARE_OR_READ:${error?.message ?? error}`); }
  return {id: S_ID, pass: failures.length === 0, failures, descriptors,
    scope: 'The wpa_spec_9ft geometry floor; other IDs retain historical equality'};
}
