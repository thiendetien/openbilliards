// Copyright (c) Meta Platforms, Inc. and affiliates.

// Submitted-index coverage of the nominal-WPA bed, returns and leather U.
const AREA_EPS = 1e-14;
const edgeKey = (a, b) => a < b ? `${a}:${b}` : `${b}:${a}`;
const pointKey = p => p.map(v => Object.is(v, -0) ? '-0' : String(v)).join(',');
const side = (a, b, p) => (b[0] - a[0]) * (p[2] - a[2]) - (b[2] - a[2]) * (p[0] - a[0]);
const area2 = (loop, positions) => loop.reduce((sum, a, i) => {
  const b = loop[(i + 1) % loop.length], p = positions[a], q = positions[b];
  return sum + p[0] * q[2] - q[0] * p[2];
}, 0);
function edges(indices) {
  const out = new Map();
  for (let i = 0; i < indices.length; i += 3) for (let j = 0; j < 3; j++) {
    const a = indices[i + j], b = indices[i + (j + 1) % 3], key = edgeKey(a, b);
    if (!out.has(key)) out.set(key, {a, b, uses: []});
    out.get(key).uses.push({triangle: i / 3, a, b});
  }
  return out;
}
function cycles(boundary) {
  const neighbours = new Map();
  for (const {a, b} of boundary) for (const [x, y] of [[a, b], [b, a]]) {
    if (!neighbours.has(x)) neighbours.set(x, []); neighbours.get(x).push(y);
  }
  if ([...neighbours.values()].some(n => n.length !== 2)) return null;
  const unvisited = new Set(neighbours.keys()), result = [];
  while (unvisited.size) {
    const first = unvisited.values().next().value, loop = []; let previous = null, current = first;
    do {
      if (!unvisited.has(current)) return null;
      unvisited.delete(current); loop.push(current);
      const next = neighbours.get(current).find(i => i !== previous);
      previous = current; current = next;
    } while (current !== first);
    result.push(loop);
  }
  return result;
}
function check(data) {
  const failures = [], reject = (code, detail = null) => failures.push({code, detail});
  const p = data.positions, bed = data.bed;
  if (!data.shared_position_attribute) reject('POSITION_NAMESPACE');
  const components = [bed, ...data.returns, ...data.collars];
  for (const mesh of components) {
    if (!mesh.index.length || mesh.index.length % 3 || mesh.index.some(i => !Number.isInteger(i) || i < 0 || i >= p.length)) {
      reject('INVALID_INDEX', mesh.name); return {pass: false, failures};
    }
  }
  if (data.returns.length !== 6 || data.collars.length !== 6) reject('SIX_COMPONENTS');
  const bedEdges = edges(bed.index), boundary = [];
  for (const e of bedEdges.values()) {
    if (e.uses.length === 1) boundary.push(e);
    else if (e.uses.length !== 2) reject('BED_EDGE_MULTIPLICITY', e);
    else if (e.uses[0].a === e.uses[1].a) reject('BED_EDGE_ORIENTATION', e);
  }
  const loops = cycles(boundary);
  if (!loops || loops.length !== 7) reject('BED_BOUNDARY_COUNT', loops?.length ?? null);
  const byArea = (loops ?? []).slice().sort((a, b) => Math.abs(area2(b, p)) - Math.abs(area2(a, p)));
  const bedUsed = [...new Set(bed.index)], duplicates = new Map();
  for (const i of bedUsed) {
    const key = pointKey(p[i]);
    if (duplicates.has(key)) reject('DUPLICATE_BED_POSITION', [duplicates.get(key), i]);
    duplicates.set(key, i);
  }
  let junctions = 0;
  for (const e of bedEdges.values()) {
    const a = p[e.a], b = p[e.b];
    for (const v of bedUsed) {
      if (v === e.a || v === e.b) continue;
      const q = p[v];
      if (q[0] < Math.min(a[0], b[0]) || q[0] > Math.max(a[0], b[0])
        || q[2] < Math.min(a[2], b[2]) || q[2] > Math.max(a[2], b[2])) continue;
      if (side(a, b, q) === 0) { reject('BED_T_JUNCTION', {edge: [e.a, e.b], vertex: v}); junctions++; }
    }
  }
  // Check the embedding, not merely Euler counts: crossing indexed edges
  // can otherwise preserve an area sum and conceal an overlapping triangle.
  const allEdges = [...bedEdges.values()]; let crossings = 0;
  for (let i = 0; i < allEdges.length; i++) for (let j = i + 1; j < allEdges.length; j++) {
    const e = allEdges[i], f = allEdges[j];
    if (e.a === f.a || e.a === f.b || e.b === f.a || e.b === f.b) continue;
    const a = p[e.a], b = p[e.b], c = p[f.a], d = p[f.b];
    if (Math.max(a[0], b[0]) < Math.min(c[0], d[0]) || Math.max(c[0], d[0]) < Math.min(a[0], b[0])
      || Math.max(a[2], b[2]) < Math.min(c[2], d[2]) || Math.max(c[2], d[2]) < Math.min(a[2], b[2])) continue;
    if (side(a, b, c) * side(a, b, d) < 0 && side(c, d, a) * side(c, d, b) < 0) {
      reject('BED_EDGE_CROSSING', [[e.a, e.b], [f.a, f.b]]); crossings++;
    }
  }
  const expected = data.expected;
  const expectedArea = Math.abs(area2(expected.outer, p)) / 2
    - expected.loops.reduce((sum, l) => sum + Math.abs(area2(l.ids, p)) / 2, 0);
  let triangleArea = 0, wrongWinding = 0;
  for (let i = 0; i < bed.index.length; i += 3) {
    const a = p[bed.index[i]], b = p[bed.index[i + 1]], c = p[bed.index[i + 2]];
    const twice = side(a, b, c);
    if (!(twice < 0)) { reject('BED_TRIANGLE_WINDING_OR_ZERO', i / 3); wrongWinding++; }
    triangleArea += Math.abs(twice) / 2;
  }
  const difference = triangleArea - expectedArea;
  if (!Number.isFinite(difference) || Math.abs(difference) > AREA_EPS) reject('BED_AREA_IDENTITY', difference);
  const expectedBoundary = new Set([expected.outer, ...expected.loops.map(l => l.ids)].flatMap(l =>
    l.map((a, i) => edgeKey(a, l[(i + 1) % l.length]))));
  const actualBoundary = new Set(boundary.map(e => edgeKey(e.a, e.b)));
  if (expectedBoundary.size !== actualBoundary.size || [...expectedBoundary].some(e => !actualBoundary.has(e))) {
    reject('BED_BOUNDARY_IDENTITY');
  }
  const returnEdges = data.returns.map(r => edges(r.index));
  const collarEdges = data.collars.map(r => edges(r.index));
  const joinRows = [];
  for (const [li, loop] of expected.loops.entries()) {
    let matchedReturn = -1, matchedCollar = -1, topEdges = 0, bottomEdges = 0;
    for (const [r, map] of returnEdges.entries()) if (loop.ids.some((a, i) => map.has(edgeKey(a, loop.ids[(i + 1) % loop.ids.length])))) {
      if (matchedReturn >= 0) reject('RETURN_PAIR_NOT_UNIQUE', li); matchedReturn = r;
    }
    for (const [c, map] of collarEdges.entries()) if (map.has(edgeKey(loop.bottom[loop.rearStart], loop.bottom[loop.rearStart + 1]))) {
      if (matchedCollar >= 0) reject('U_PAIR_NOT_UNIQUE', li); matchedCollar = c;
    }
    if (matchedReturn < 0 || matchedCollar < 0) { reject('MISSING_JOIN_COMPONENT', li); continue; }
    const re = returnEdges[matchedReturn], ce = collarEdges[matchedCollar];
    const loopKeys = new Set();
    for (const v of loop.ids) {
      const key = pointKey(p[v]);
      if (loopKeys.has(key)) reject('DUPLICATE_APERTURE_POSITION', li); loopKeys.add(key);
    }
    for (let i = 0; i < loop.ids.length; i++) {
      const key = edgeKey(loop.ids[i], loop.ids[(i + 1) % loop.ids.length]);
      if (bedEdges.get(key)?.uses.length !== 1 || re.get(key)?.uses.length !== 1) reject('BED_RETURN_SHARED_INDEX', {loop: li, edge: key});
      else topEdges++;
    }
    for (let i = loop.rearStart; i < loop.rearEnd; i++) {
      const low = edgeKey(loop.bottom[i], loop.bottom[i + 1]), high = edgeKey(loop.ids[i], loop.ids[i + 1]);
      if (re.get(low)?.uses.length !== 1 || ce.get(low)?.uses.length !== 1) reject('RETURN_U_SHARED_INDEX', {loop: li, edge: low});
      else bottomEdges++;
      if (ce.get(high)?.uses.length !== 1) reject('BED_U_SHARED_INDEX', {loop: li, edge: high});
    }
    // Any coincident split index on either join is a failure even if another
    // correctly indexed face still supplies the expected edge.
    const joinIds = new Set([...loop.ids, ...loop.bottom.slice(loop.rearStart, loop.rearEnd + 1)]);
    const joinPositions = new Map([...joinIds].map(i => [pointKey(p[i]), i]));
    for (const m of [data.returns[matchedReturn], data.collars[matchedCollar]]) for (const i of new Set(m.index)) {
      const original = joinPositions.get(pointKey(p[i]));
      if (original !== undefined && original !== i) reject('SPLIT_JOIN_POSITION', {loop: li, original, split: i});
    }
    const lowerVertices = [...new Set(data.collars[matchedCollar].index)]
      .filter(v => p[v][1] === p[loop.bottom[loop.rearStart]][1]);
    for (let i = loop.rearStart; i < loop.rearEnd; i++) {
      const a = loop.bottom[i], b = loop.bottom[i + 1];
      for (const v of lowerVertices) if (v !== a && v !== b
        && p[v][0] >= Math.min(p[a][0], p[b][0]) && p[v][0] <= Math.max(p[a][0], p[b][0])
        && p[v][2] >= Math.min(p[a][2], p[b][2]) && p[v][2] <= Math.max(p[a][2], p[b][2])
        && side(p[a], p[b], p[v]) === 0) reject('RETURN_U_T_JUNCTION', {loop: li, edge: [a, b], vertex: v});
    }
    joinRows.push({loop: li, return: data.returns[matchedReturn].name, collar: data.collars[matchedCollar].name,
      aperture_edges: topEdges, return_U_edges: bottomEdges});
  }
  return {pass: failures.length === 0, failures, triangles: bed.index.length / 3,
    bed_vertices: bedUsed.length, boundary_loops: byArea.map(l => ({vertices: l.length, signed_area_m2: area2(l, p) / 2})),
    junctions, crossings, wrongWinding, joins: joinRows,
    area: {arithmetic: 'binary64 shoelace / determinant; existing projection AREA_EPS',
      outline_minus_six_apertures_m2: expectedArea, triangle_sum_m2: triangleArea,
      difference_m2: difference, allowed_arithmetic_area_m2: AREA_EPS}};
}
export {check};
