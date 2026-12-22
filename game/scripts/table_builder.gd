# Copyright (c) 2026 Bida Sim fork authors.
#
# table_builder.gd — builds the table from the KERNEL's own Table JSON
# (PoolSim.table_json()), in kernel coordinates (metres, z-up, origin at the
# table centre). The parent node is rotated -90° about X, so z is "up".
#
# What is exact (physics-facing): every cushion NOSE lies on a kernel linear
# segment at the kernel's nose height, the jaw tips are the kernel's arcs, and
# the cloth holes are the kernel's pocket circles. Everything else (rail
# width, apron, legs, wood) is decoration.
#
# Holes are cut in 2-D (Geometry2D polygon clipping) and extruded into plain
# static meshes once at build time (cheap on phones).
class_name TableBuilder
extends RefCounted

const RAIL_WIDTH := 0.125       # wood rail cap, behind the cushion [m]
const CUSHION_DEPTH := 0.048    # cushion rubber, nose to rail [m]
const CUSHION_TOP_EXTRA := 0.006
const BED_HEIGHT := 0.72        # floor to cloth [m] (reference model: 0.717)


static var _cloth: StandardMaterial3D          # bed
static var _cushion_cloth: StandardMaterial3D


## The weave is a grey texture; the colour is the albedo tint, so it can change live.
static func cloth_material() -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.9
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.90, 0.90, 0.90))
	ramp.set_color(1, Color(1.0, 1.0, 1.0))
	tex.color_ramp = ramp
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.uv1_scale = Vector3(60, 60, 1)
	m.roughness = 0.97
	m.metallic_specular = 0.2
	return m


static func set_cloth_color(color: Color) -> void:
	_cloth.albedo_color = color
	_cushion_cloth.albedo_color = color.darkened(0.08)


static func wood_material() -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.width = 1024
	tex.height = 64   # stretched noise reads as grain
	tex.seamless = true
	tex.noise = noise
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.16, 0.06, 0.025))
	ramp.set_color(1, Color(0.36, 0.15, 0.06))
	tex.color_ramp = ramp
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(1.2, 1.2, 1.2)
	m.roughness = 0.32
	m.clearcoat_enabled = true
	m.clearcoat = 0.6
	m.clearcoat_roughness = 0.15
	return m


static func _mat(color: Color, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m


# --- cushion profile ----------------------------------------------------------
# Profile points are Vector2(d, z): d = distance BEHIND the nose line, z up.
# The list runs clockwise in (d, z) (nose up and over the rounded top, down
# the back, along the bed), so an edge's outward normal is (-ez, ed).

## Rounded rubber profile: undercut below the nose, the nose exactly at the
## kernel's height, then a quarter-round up to the top which rises gently to
## the rail. Returns [points, smooth flags].
static func cushion_profile(nose_h: float, top: float, depth: float) -> Array:
	var pts: Array[Vector2] = [Vector2(0.012, 0.0), Vector2(0.0, nose_h)]
	var smooth: Array[bool] = [false, true]
	var rr: float = top - nose_h               # radius of the rounded nose-top
	for i in range(1, 7):
		var ang := PI - PI * 0.5 * i / 6.0     # 180° → 90° around (rr, nose_h)
		pts.append(Vector2(rr + rr * cos(ang), nose_h + rr * sin(ang)))
		smooth.append(true)
	pts.append(Vector2(depth * 0.55, top + 0.0012))
	smooth.append(true)
	pts.append(Vector2(depth, top + 0.0018))   # back top edge (sharp)
	smooth.append(false)
	pts.append(Vector2(depth, 0.0))
	smooth.append(false)
	return [pts, smooth]


static func _edge_normals(pts: Array) -> Array:
	var en: Array[Vector2] = []
	var n := pts.size()
	for i in n:
		var e: Vector2 = pts[(i + 1) % n] - pts[i]
		en.append(Vector2(-e.y, e.x).normalized())
	return en


static func _vertex_normals(pts: Array, en: Array) -> Array:
	var vn: Array[Vector2] = []
	var n := pts.size()
	for i in n:
		vn.append((en[(i - 1 + n) % n] + en[i]).normalized())
	return vn


## Extrude the profile along one kernel segment (nose on the segment line).
static func _cushion_mesh(st: SurfaceTool, p1: Vector2, p2: Vector2, prof: Array) -> void:
	var pts: Array = prof[0]
	var smooth: Array = prof[1]
	var d := p2 - p1
	var dir := d.normalized()
	var out := -Vector2(-d.y, d.x).normalized()   # away from the playing area
	var en := _edge_normals(pts)
	var vn := _vertex_normals(pts, en)
	var n := pts.size()
	var a: Array[Vector3] = []
	var b: Array[Vector3] = []
	for pr in pts:
		var o: Vector2 = out * pr.x
		a.append(Vector3(p1.x + o.x, p1.y + o.y, pr.y))
		b.append(Vector3(p2.x + o.x, p2.y + o.y, pr.y))
	var to3 := func(v: Vector2) -> Vector3: return Vector3(out.x * v.x, out.y * v.x, v.y)
	for i in n:
		var j := (i + 1) % n
		var ni: Vector3 = to3.call(vn[i] if smooth[i] else en[i])
		var nj: Vector3 = to3.call(vn[j] if smooth[j] else en[i])
		st.set_normal(ni); st.add_vertex(a[i])
		st.set_normal(ni); st.add_vertex(b[i])
		st.set_normal(nj); st.add_vertex(b[j])
		st.set_normal(ni); st.add_vertex(a[i])
		st.set_normal(nj); st.add_vertex(b[j])
		st.set_normal(nj); st.add_vertex(a[j])
	# end caps (fans from the bottom-front point)
	var n1 := Vector3(-dir.x, -dir.y, 0)
	var n2 := Vector3(dir.x, dir.y, 0)
	for i in range(1, n - 1):
		st.set_normal(n1); st.add_vertex(a[0])
		st.set_normal(n1); st.add_vertex(a[i + 1])
		st.set_normal(n1); st.add_vertex(a[i])
		st.set_normal(n2); st.add_vertex(b[0])
		st.set_normal(n2); st.add_vertex(b[i])
		st.set_normal(n2); st.add_vertex(b[i + 1])


## Sweep the cushion profile around an arc: the nose follows the circle, the
## rubber lies toward the centre (depth clamped inside the radius — the solid
## behind it belongs to the neighbouring segment extrusions).
static func _sweep_arc(st: SurfaceTool, c: Vector2, r: float, a0: float, sweep: float, prof: Array, steps := 14) -> void:
	var pts: Array = prof[0]
	var smooth: Array = prof[1]
	var en := _edge_normals(pts)
	var vn := _vertex_normals(pts, en)
	var m: int = pts.size()
	var rings: Array = []
	var dirs: Array = []
	for i in steps + 1:
		var ang := a0 + sweep * i / steps
		var radial := Vector2(cos(ang), sin(ang))
		var ring: Array[Vector3] = []
		for pr in pts:
			var dd: float = min(pr.x, r * 0.97)
			var pp := c + radial * (r - dd)
			ring.append(Vector3(pp.x, pp.y, pr.y))
		rings.append(ring)
		dirs.append(-radial)                       # "behind the nose" = toward the centre
	for i in steps:
		var A: Array = rings[i]
		var B: Array = rings[i + 1]
		var oa: Vector2 = dirs[i]
		var ob: Vector2 = dirs[i + 1]
		for k in m - 1:
			var nk: Vector2 = vn[k] if smooth[k] else en[k]
			var nk1: Vector2 = vn[k + 1] if smooth[k + 1] else en[k]
			var na := Vector3(oa.x * nk.x, oa.y * nk.x, nk.y)
			var nb := Vector3(ob.x * nk.x, ob.y * nk.x, nk.y)
			var na1 := Vector3(oa.x * nk1.x, oa.y * nk1.x, nk1.y)
			var nb1 := Vector3(ob.x * nk1.x, ob.y * nk1.x, nk1.y)
			st.set_normal(na); st.add_vertex(A[k])
			st.set_normal(nb); st.add_vertex(B[k])
			st.set_normal(nb1); st.add_vertex(B[k + 1])
			st.set_normal(na); st.add_vertex(A[k])
			st.set_normal(nb1); st.add_vertex(B[k + 1])
			st.set_normal(na1); st.add_vertex(A[k + 1])


static func _circle_poly(c: Vector2, r: float, sides := 48) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in sides:
		var t := TAU * i / sides
		pts.append(c + Vector2(cos(t), sin(t)) * r)
	return pts


static func _rect_poly(x0: float, y0: float, x1: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])


## rect minus circles → list of outer polygons (holes never occur here: every
## pocket circle crosses an edge of the pieces it cuts)
static func _cut(poly: PackedVector2Array, holes: Array) -> Array:
	var pieces: Array = [poly]
	for h in holes:
		var next: Array = []
		for pc in pieces:
			for r in Geometry2D.clip_polygons(pc, h):
				if not Geometry2D.is_polygon_clockwise(r):
					next.append(r)
		pieces = next
	return pieces


## extrude 2-D polygons (kernel XY) from z0 to z1 into `st`
static func _extrude(st: SurfaceTool, polys: Array, z0: float, z1: float) -> void:
	for poly in polys:
		var idx := Geometry2D.triangulate_polygon(poly)
		for i in range(0, idx.size(), 3):
			var p0: Vector2 = poly[idx[i]]
			var p1: Vector2 = poly[idx[i + 1]]
			var p2: Vector2 = poly[idx[i + 2]]
			st.add_vertex(Vector3(p0.x, p0.y, z1)); st.add_vertex(Vector3(p2.x, p2.y, z1)); st.add_vertex(Vector3(p1.x, p1.y, z1))
		var n: int = poly.size()
		for i in n:
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % n]
			st.add_vertex(Vector3(a.x, a.y, z0)); st.add_vertex(Vector3(b.x, b.y, z0)); st.add_vertex(Vector3(b.x, b.y, z1))
			st.add_vertex(Vector3(a.x, a.y, z0)); st.add_vertex(Vector3(b.x, b.y, z1)); st.add_vertex(Vector3(a.x, a.y, z1))


static func _commit(st: SurfaceTool, parent: Node3D, mat: Material) -> MeshInstance3D:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)
	return mi


static func build(parent: Node3D, table: Dictionary, cloth_color: Color, decor := true) -> void:
	var w: float = table["width"]
	var l: float = table["length"]
	_cloth = cloth_material()
	_cushion_cloth = cloth_material()
	set_cloth_color(cloth_color)
	_cushion_cloth.cull_mode = BaseMaterial3D.CULL_DISABLED   # swept jaw faces wind either way
	var wood := wood_material()

	var nose_h := 0.0
	for seg in table["linear"]:
		nose_h = max(nose_h, float(seg["height"]))
	var cushion_top := nose_h + CUSHION_TOP_EXTRA
	var rail_top := cushion_top + 0.001
	var inner_w := w + 2.0 * CUSHION_DEPTH
	var inner_l := l + 2.0 * CUSHION_DEPTH
	var outer_w := inner_w + 2.0 * RAIL_WIDTH
	var outer_l := inner_l + 2.0 * RAIL_WIDTH

	var pockets: Array[Vector2] = []
	var pocket_r: Array[float] = []
	for p in table["pockets"]:
		pockets.append(Vector2(p["center"]["x"], p["center"]["y"]))
		pocket_r.append(float(p["radius"]))

	# 1) bed (slate + cloth) with the kernel's pocket circles cut out
	var bed_holes: Array = []
	for i in pockets.size():
		bed_holes.append(_circle_poly(pockets[i], pocket_r[i]))
	var bst := SurfaceTool.new()
	bst.begin(Mesh.PRIMITIVE_TRIANGLES)
	bst.set_smooth_group(-1)   # flat normals: no shading bleed across big triangles
	var bx := inner_w * 0.5 + 0.004
	var by := inner_l * 0.5 + 0.004
	_extrude(bst, _cut(_rect_poly(-bx, -by, bx, by), bed_holes), -0.04, 0.0)
	_commit(bst, parent, _cloth)

	# 2) cushions: one continuous rubber strip per rail, swept along the
	# kernel's nose polyline facing -> jaw arc -> rail -> jaw arc -> facing (the
	# arcs are tangent, so the polyline is smooth). Everything behind the nose
	# is clamped to the rail's back line, so no block pokes out at a pocket.
	var profile := cushion_profile(nose_h, cushion_top, CUSHION_DEPTH + 0.004)
	var pts: Array = profile[0]
	var back_d: float = pts[pts.size() - 2].x
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top_z: float = cushion_top + 0.0006
	for chain in _rail_chains(table):
		_sweep_chain(st, chain, profile, back_d)
		_cap_chain(st, chain, back_d, top_z, (cushion_top - nose_h) * 0.9)
	var cm := MeshInstance3D.new()
	cm.mesh = st.commit()
	cm.material_override = _cushion_cloth
	parent.add_child(cm)

	if decor:   # wood rails, liners, apron, legs — replaced by the .glb model when present
		# 3) wood rails: four pieces around the cushions, pocket mouths cut out
		var rail_holes: Array = []
		for i in pockets.size():
			rail_holes.append(_circle_poly(pockets[i], pocket_r[i] * 1.16))
		var rst := SurfaceTool.new()
		rst.begin(Mesh.PRIMITIVE_TRIANGLES)
		rst.set_smooth_group(-1)
		var ix := inner_w * 0.5
		var iy := inner_l * 0.5
		var ox := outer_w * 0.5
		var oy := outer_l * 0.5
		for piece in [_rect_poly(-ox, -oy, -ix, oy), _rect_poly(ix, -oy, ox, oy),
				_rect_poly(-ix, -oy, ix, -iy), _rect_poly(-ix, iy, ix, oy)]:
			_extrude(rst, _cut(piece, rail_holes), -0.07, rail_top)
		_commit(rst, parent, wood)

		# 4) pocket liners: an open black cup inside each mouth
		var liner_mat := _mat(Color(0.015, 0.015, 0.015), 0.6)
		liner_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		for i in pockets.size():
			var cup := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = pocket_r[i] * 1.15
			cyl.bottom_radius = pocket_r[i] * 0.95
			cyl.height = rail_top + 0.16
			cyl.cap_top = false
			cyl.radial_segments = 40
			cup.mesh = cyl
			cup.material_override = liner_mat
			cup.position = Vector3(pockets[i].x, pockets[i].y, (rail_top - 0.16) * 0.5 - 0.001)
			cup.rotation = Vector3(PI * 0.5, 0, 0)
			parent.add_child(cup)

		# 5) apron, legs, floor
		var apron := MeshInstance3D.new()
		var ab := BoxMesh.new()
		ab.size = Vector3(outer_w - 0.04, outer_l - 0.04, 0.16)
		apron.mesh = ab
		apron.material_override = wood
		apron.position = Vector3(0, 0, -0.07 - 0.08)
		parent.add_child(apron)
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 0.0, 1.0]:
				if sy == 0.0:
					continue
				var leg := MeshInstance3D.new()
				var lb := BoxMesh.new()
				lb.size = Vector3(0.14, 0.14, BED_HEIGHT - 0.2)
				leg.mesh = lb
				leg.material_override = wood
				leg.position = Vector3(sx * (outer_w * 0.5 - 0.15), sy * (outer_l * 0.5 - 0.2), -0.23 - (BED_HEIGHT - 0.2) * 0.5)
				parent.add_child(leg)
	var floor_mi := MeshInstance3D.new()
	var fp := PlaneMesh.new()
	fp.size = Vector2(14, 14)
	floor_mi.mesh = fp
	floor_mi.material_override = _mat(Color(0.09, 0.07, 0.06), 0.7)
	floor_mi.position = Vector3(0, 0, -BED_HEIGHT)
	floor_mi.rotation = Vector3(PI * 0.5, 0, 0)   # plane normal Y → kernel Z
	parent.add_child(floor_mi)

	if decor:   # the .glb table model brings its own diamonds
		# 6) diamonds inlaid in the rail caps (sights at 1/8 of the length, 1/4 of the width)
		var dmat := _mat(Color(0.93, 0.91, 0.84), 0.25)
		var rail_mid_x := inner_w * 0.5 + RAIL_WIDTH * 0.45
		var rail_mid_y := inner_l * 0.5 + RAIL_WIDTH * 0.45
		for i in range(1, 8):
			if i == 4:
				continue   # side pocket
			var y := -l * 0.5 + l * i / 8.0
			for sx in [-1.0, 1.0]:
				_diamond(parent, Vector3(sx * rail_mid_x, y, rail_top + 0.0005), dmat)
		for i in range(1, 4):
			var x := -w * 0.5 + w * i / 4.0
			for sy in [-1.0, 1.0]:
				_diamond(parent, Vector3(x, sy * rail_mid_y, rail_top + 0.0005), dmat)


static func _diamond(parent: Node3D, pos: Vector3, mat: Material) -> void:
	var d := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.011, 0.011, 0.001)
	d.mesh = bm
	d.material_override = mat
	d.position = pos
	d.rotation = Vector3(0, 0, PI * 0.25)
	parent.add_child(d)


# ---- continuous cushions ---------------------------------------------------------
## One triangle wound so its FRONT faces along the intended normal (Godot: front
## faces are clockwise as seen by the viewer). Folds in a sweep then light
## correctly instead of showing their dark back face.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		var tv := b; b = c; c = tv
		var tn := nb; nb = nc; nc = tn
	st.set_normal(na); st.add_vertex(a)
	st.set_normal(nb); st.add_vertex(b)
	st.set_normal(nc); st.add_vertex(c)


## For every main rail segment: the nose polyline from one pocket facing's free
## end, around the jaw arc, along the rail, around the other jaw, to the other
## facing's free end. Returns [{pts, p1, out_main}].
static func _rail_chains(table: Dictionary) -> Array:
	var segs: Array = []
	for sg in table["linear"]:
		segs.append([Vector2(sg["p1"]["x"], sg["p1"]["y"]), Vector2(sg["p2"]["x"], sg["p2"]["y"])])
	var arcs: Array = []
	for ac in table.get("circular", []):
		arcs.append([Vector2(ac["center"]["x"], ac["center"]["y"]), float(ac["radius"])])
	var on_arc := func(p: Vector2, arc: Array) -> bool: return abs(p.distance_to(arc[0]) - arc[1]) < 2e-4
	var chains: Array = []
	for si in segs.size():
		var p1: Vector2 = segs[si][0]
		var p2: Vector2 = segs[si][1]
		if p1.distance_to(p2) < 0.2:
			continue   # a pocket facing: it joins its rail's chain
		# extension through the arc touching `e` and the facing on its far side;
		# returns the points from the facing's free end up to (excluding) e
		var extend := func(e: Vector2) -> Array:
			for arc in arcs:
				if not on_arc.call(e, arc):
					continue
				for sj in segs.size():
					if sj == si:
						continue
					for k in 2:
						var q: Vector2 = segs[sj][k]
						if q.distance_to(e) > 1e-6 and on_arc.call(q, arc):
							var free: Vector2 = segs[sj][1 - k]
							var c: Vector2 = arc[0]
							var a0 := (q - c).angle()
							var sw := wrapf((e - c).angle() - a0, -PI, PI)
							var out: Array = [free]
							for i in 13:
								out.append(c + Vector2.from_angle(a0 + sw * i / 13.0) * arc[1])
							return out
			return []
		var head: Array = extend.call(p1)
		var tail: Array = extend.call(p2)
		tail.reverse()
		var chain: Array = head + [p1, p2] + tail
		chains.append({"pts": chain, "p1": p1, "out_main": Vector2((p2 - p1).y, -(p2 - p1).x).normalized()})
	return chains


static func _sweep_chain(st: SurfaceTool, chain: Dictionary, prof: Array, back_d: float) -> void:
	var raw: Array = chain["pts"]
	var P: Array[Vector2] = []
	for q in raw:
		if P.is_empty() or P[P.size() - 1].distance_to(q) > 1e-6:
			P.append(q)
	var n := P.size()
	if n < 2:
		return
	var pts: Array = prof[0]
	var smooth: Array = prof[1]
	var en := _edge_normals(pts)
	var vn := _vertex_normals(pts, en)
	var m := pts.size()
	var p1: Vector2 = chain["p1"]
	var om: Vector2 = chain["out_main"]
	var rings: Array = []
	var outs: Array = []
	var tans: Array = []
	for i in n:
		var t := (P[min(i + 1, n - 1)] - P[max(i - 1, 0)]).normalized()
		var o := Vector2(t.y, -t.x)            # away from the playing area
		var ring: Array[Vector3] = []
		for pr in pts:
			var v: Vector2 = P[i] + o * pr.x
			var over := (v - p1).dot(om) - back_d
			if over > 0.0:
				v -= om * over                     # never behind the rail's back line
			ring.append(Vector3(v.x, v.y, pr.y))
		rings.append(ring)
		outs.append(o)
		tans.append(t)
	for i in n - 1:
		var A: Array = rings[i]
		var B: Array = rings[i + 1]
		var oa: Vector2 = outs[i]
		var ob: Vector2 = outs[i + 1]
		for k in m - 1:
			var nk: Vector2 = vn[k] if smooth[k] else en[k]
			var nk1: Vector2 = vn[k + 1] if smooth[k + 1] else en[k]
			var na := Vector3(oa.x * nk.x, oa.y * nk.x, nk.y)
			var nb := Vector3(ob.x * nk.x, ob.y * nk.x, nk.y)
			var na1 := Vector3(oa.x * nk1.x, oa.y * nk1.x, nk1.y)
			var nb1 := Vector3(ob.x * nk1.x, ob.y * nk1.x, nk1.y)
			_tri(st, A[k], B[k], B[k + 1], na, nb, nb1)
			_tri(st, A[k], B[k + 1], A[k + 1], na, nb1, na1)
	# end caps where the facings meet the pocket
	for e in [[0, -1.0], [n - 1, 1.0]]:
		var ring: Array = rings[e[0]]
		var t: Vector2 = tans[e[0]]
		var nc: Vector3 = Vector3(t.x, t.y, 0) * float(e[1])
		for k in range(1, m - 1):
			_tri(st, ring[0], ring[k], ring[k + 1], nc, nc, nc)


## Flat top over the whole rubber strip (nose offset inward to the back line):
## closes the folds the sweep leaves behind tight jaw arcs.
static func _cap_chain(st: SurfaceTool, chain: Dictionary, back_d: float, z: float, inset: float) -> void:
	var raw: Array = chain["pts"]
	var P: Array[Vector2] = []
	for q in raw:
		if P.is_empty() or P[P.size() - 1].distance_to(q) > 1e-6:
			P.append(q)
	var n := P.size()
	if n < 2:
		return
	var p1: Vector2 = chain["p1"]
	var om: Vector2 = chain["out_main"]
	# quads from the inset nose curve straight back to the back line (a strip,
	# not one polygon: the jaw arcs make the outline self-intersect)
	var up := Vector3(0, 0, 1)
	var front: Array[Vector2] = []
	var back: Array[Vector2] = []
	for i in n:
		var t := (P[min(i + 1, n - 1)] - P[max(i - 1, 0)]).normalized()
		var f: Vector2 = P[i] + Vector2(t.y, -t.x) * inset
		front.append(f)
		back.append(f - om * ((f - p1).dot(om) - back_d))
	for i in n - 1:
		var q: Array[Vector3] = []
		for v in [front[i], front[i + 1], back[i + 1], back[i]]:
			q.append(Vector3(v.x, v.y, z))
		_tri(st, q[0], q[1], q[2], up, up, up)
		_tri(st, q[0], q[2], q[3], up, up, up)
