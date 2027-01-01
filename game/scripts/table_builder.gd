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
const CUSHION_DEPTH := 0.0548    # cushion rubber, nose to rail [m]
const CUSHION_TOP_EXTRA := 0.006
const CUSHION_EDGE := 0.0015     # how far the cloth is rounded over the nose [m]
const CUSHION_UNDERCUT := 0.022 # its foot stands this far back: the front leans over the bed [m]
const CORNER_CUT := 0.0062       # how far the foot of a corner pocket facing stands back [m]
const SIDE_CUT := 0.002         # and of a side pocket facing
const FRONT_SHADE := 0.55       # the rail front, turned to the floor, against the top
const FACING_END := CUSHION_DEPTH - 0.0005       # facings stop at the casting: past it they show in the hole
const FACING_STEPS := 8         # pieces along a pocket facing
const TOP_STEPS := 5            # pieces across the top of a cushion
const WORN := 0.056             # how used the cloth looks, 0: new
const TWILL_SIZE := 0.024       # one repeat of the weave [m]
const CLOTH_DROP := 0.022       # the cloth goes this far down the slate in a pocket [m]
const POCKET_LIP := 0.006       # the slate rounds off this far before the hole (pocket_fall.rs LIP) [m]
const BED_HEIGHT := 0.72        # floor to cloth [m] (reference model: 0.717)


static var _weave: ImageTexture
static var _liner: ShaderMaterial
static var _cloth: ShaderMaterial          # bed
static var _cushion_cloth: ShaderMaterial


## The weave is a grey texture; the colour is a tint, so it can change live.
static func cloth_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/cloth.gdshader")
	m.set_shader_parameter("weave", twill())
	m.set_shader_parameter("repeat_m", TWILL_SIZE)
	return m


## Worsted cloth from close by, a twill: every thread runs over two and dives under
## the third, one step further along than its neighbour, which draws slanting ribs.
## Far away the mipmaps melt it into a plain colour.
static func twill() -> ImageTexture:
	if _weave == null:
		_weave = _twill()
	return _weave


static func _twill() -> ImageTexture:
	const N := 512
	const THREADS := 30
	var img := Image.create(N, N, false, Image.FORMAT_L8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for y in N:
		for x in N:
			var u := float(x) / N * THREADS
			var v := float(y) / N * THREADS
			var i := int(u)
			var at := fposmod(v + i, 3.0)                 # along the thread: 0..2 on top
			var round_u := 1.0 - pow(absf(u - i - 0.5) * 2.0, 2.0)
			var g := 0.70
			if at < 2.1:
				g += 0.30 * sqrt(maxf(round_u, 0.0)) * (1.0 - pow(absf(at / 2.1 - 0.5) * 2.0, 4.0))
			g += rng.randf_range(-0.03, 0.03)
			img.set_pixel(x, y, Color(g, g, g))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## The leather inside the pockets, fading into the dark further down.
static func liner_material() -> ShaderMaterial:
	if _liner == null:
		_liner = ShaderMaterial.new()
		_liner.render_priority = Look.FIRST["table"]
		_liner.shader = preload("res://shaders/liner.gdshader")
	return _liner


## The balls throw their shadow on the inside of the pockets (world centres, w: 1 = there).
static func set_liner_balls(at: PackedVector4Array) -> void:
	var m := liner_material()
	m.set_shader_parameter("balls", at)
	m.set_shader_parameter("count", at.size())


static var on_cloth: Array[ShaderMaterial] = []   # what lies on it: the cue's shadow falls there too
static var _shell := {}          # what (see table.gdshaderinc): material
static var _built: Array[Node3D] = []      # the bed and the cushions as build() made them
static var _lit := {}            # name of a surface in lit_*.res: its material
static var _lit_on := false
const FINE := "res://assets/ultra/"     # for the Ultra level and, most of it, High
static var _light := ""          # which bake the table in use has
static var _look := {}           # of the cloth in this hall (look.gd)
static var _tint := Color(0.3, 0.3, 0.3)

# Tables whose light has been worked out (tools/table_light.gd): the whole table is one mesh.
const LIT_WHAT := {"BS_Black": 5, "BS_Chrome": 6, "BS_Collar": 7, "BS_Diamond": 8, "BS_Side": 5}
const PRINT := 0.95              # how strong the name on the cushions is
const INK := Vector3(0.012, 0.012, 0.014)
const CHALKY := Vector3(0.20, 0.20, 0.20)
const LIT_GAIN := 3.1            # brightness of the cloth on the screen


## The table with the surfaces of the Ultra level. `finer`: and its light, twice as fine; what has
## none of its own (assets/ultra/table_*) keeps the other.
static func set_fine(on: bool, finer: bool) -> void:
	liner_material().shader = load("res://shaders/liner_ultra.gdshader" if on else "res://shaders/liner.gdshader")
	if on:
		liner_material().set_shader_parameter("hide", load(FINE + "leather.webp"))
	for id: String in _lit:
		var m: ShaderMaterial = _lit[id]
		var top := not LIT_WHAT.has(id)
		m.shader = load("res://shaders/%s.gdshader" % (("cloth_ultra" if top else "table_ultra" if Look.ultra() else "table_high") if on else "cloth_lit" if top else "table_lit"))
		if on:
			for what: String in ({"fibres": "fibres"} if top else {"timber": "wood", "hide": "leather"}):
				m.set_shader_parameter(what, load(FINE + {"fibres": "fibres", "timber": "wood", "hide": "leather"}[what] + ".webp"))
		if on and not top:
			m.set_shader_parameter("painted", 1.0 if _light.begins_with("wedge") else 0.0)      # Emerald
		var light := FINE + "table_%s_%s.webp" % [_light, "cloth" if top else "shell"]
		m.set_shader_parameter("light_map", load(light) if finer and ResourceLoader.exists(light) else _coarse(top))


## The light every level has. The cloth is the same on all tables.
static func _coarse(cloth: bool) -> Texture2D:
	return load("res://assets/table/light_%s_cloth.webp" % _light.replace(_light.get_slice("_", 0), "arch") if cloth else "res://assets/table/light_%s_shell.webp" % _light)


static func set_look(how: Dictionary) -> void:
	_look = how
	for id: String in ["cloth", "lip", "cushions"]:
		if _lit.has(id):
			for what: String in how:
				_lit[id].set_shader_parameter(what, how[what])


## The black wood polished (1) or as it is in a game (0).
static func set_gloss(much: float) -> void:
	if _lit.has("BS_Black"):
		_lit["BS_Black"].set_shader_parameter("gloss", much)


## The whole table, `model`, with its light worked out, mirroring `around`.
## `light`: which bake, by the lamp over it. `shades`: that is two round ones. `stain`: of the black wood.
## `dark`: the lamps only reach the bed: the hall fills in the cushions, the castings are brushed.
## `frame`: one bright frame hangs over it. `plate`: the metal of the castings. `side`: the stain of the body and the legs.
static func lit(model: String, light: String, around: Cubemap, hall_half: Vector3, half: Vector2, shades := false, stain := Vector3.ONE, edge := Vector3(0.040, 0.046, 0.058), dark := false, frame := false, plate := Vector3.ONE, side := Vector3.ONE) -> MeshInstance3D:
	if _lit.is_empty():
		for id: String in ["cloth", "lip", "cushions"] + LIT_WHAT.keys():
			var on_top := id in ["cloth", "lip", "cushions"]
			var m := ShaderMaterial.new()
			if on_top:
				m.shader = preload("res://shaders/cloth_lit.gdshader")
				m.set_shader_parameter("weave", twill())
				m.set_shader_parameter("repeat_m", TWILL_SIZE)
				m.set_shader_parameter("gain", LIT_GAIN)
			else:
				m.shader = preload("res://shaders/table_lit.gdshader")
				m.set_shader_parameter("what", LIT_WHAT[id])
				m.set_shader_parameter("grain", CueStick.grain())
				m.set_shader_parameter("touch", preload("res://assets/table/touch.png"))
			m.render_priority = Look.FIRST["cloth" if on_top else "table"]
			_lit[id] = m
		_lit["cloth"].set_shader_parameter("chalked", half)
		_lit["cloth"].set_shader_parameter("wear", preload("res://assets/table/wear.png"))
		_lit["cloth"].set_shader_parameter("worn", WORN)
		set_cloth_color(_tint)
	_light = light
	for id: String in _lit:
		_lit[id].set_shader_parameter("light_map", _coarse(not LIT_WHAT.has(id)))
		_lit[id].set_shader_parameter("satin" if LIT_WHAT.has(id) else "fill", (1.0 if LIT_WHAT.has(id) else 0.22) if dark else 0.0)
	for id: String in LIT_WHAT:
		_lit[id].set_shader_parameter("shades", shades)
		_lit[id].set_shader_parameter("stain", side if id == "BS_Side" else stain)
		_lit[id].set_shader_parameter("frame", frame)
		_lit[id].set_shader_parameter("plate", plate)
		_lit[id].set_shader_parameter("edge", edge)
		_lit[id].set_shader_parameter("hall", around)
		_lit[id].set_shader_parameter("hall_half", hall_half)
	set_look(_look)
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://assets/table/lit_%s.res" % model)
	for s in mi.mesh.get_surface_count():      # the leather in the pockets keeps its own light: smoother than a bake
		mi.set_surface_override_material(s, _lit.get((mi.mesh as ArrayMesh).surface_get_name(s), liner_material()))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## With a lit table the pieces from build() have nothing to show.
static func use_lit(on: bool) -> void:
	_lit_on = on
	for n in _built:
		n.visible = not on


## Wood, castings, metal strip, body, black wood or chrome of the table.
static func shell(what: int) -> ShaderMaterial:
	if not _shell.has(what):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/table.gdshader")
		m.set_shader_parameter("what", what)
		m.set_shader_parameter("grain", CueStick.grain())
		m.set_shader_parameter("touch", preload("res://assets/table/touch.png"))
		m.render_priority = Look.FIRST["table"]
		_shell[what] = m
	return _shell[what]


## The cue's shadow on the cloth; Vector3.INF = there is no cue.
static func set_cue(tip: Vector3, butt: Vector3) -> void:
	for m in [_cloth, _cushion_cloth] + on_cloth + _shell.values() + _lit.values():
		m.set_shader_parameter("cue_tip", tip if tip != Vector3.INF else Vector3(0, 100, 0))
		m.set_shader_parameter("cue_butt", butt if tip != Vector3.INF else Vector3(0, 100, 1))


static func set_cloth_color(color: Color) -> void:
	_tint = color
	for m: ShaderMaterial in _lit.values():
		m.set_shader_parameter("cloth_bounce", color)
		m.set_shader_parameter("tint", color)
	if _lit.has("cushions"):      # black ink on a light cloth, grey on a dark one
		_lit["cushions"].set_shader_parameter("ink", INK if color.get_luminance() > 0.24 else CHALKY)
		_lit["cushions"].set_shader_parameter("printed", PRINT)
		_lit["cushions"].set_shader_parameter("words", preload("res://assets/table/print.webp"))
	if _cloth == null:
		return
	_cloth.set_shader_parameter("tint", color)
	_cushion_cloth.set_shader_parameter("tint", color.darkened(0.08))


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
# Points are Vector2(d, z): d = distance BEHIND the nose line, z up.

## The front of the rubber: undercut below the nose, the nose exactly at the
## kernel's height, then a tight turn into the flat top. Returns [points, normals].
static func cushion_profile(nose_h: float) -> Array:
	var under := Vector2(-nose_h, -CUSHION_UNDERCUT).normalized()
	var pts: Array[Vector2] = [Vector2(CUSHION_UNDERCUT, 0.0), Vector2(0.0, nose_h)]
	var normals: Array[Vector2] = [under, (under + Vector2.LEFT).normalized()]
	for i in range(1, 6):
		var n := Vector2.from_angle(PI - PI * 0.5 * i / 5.0)
		pts.append(Vector2(CUSHION_EDGE, nose_h) + n * CUSHION_EDGE)
		normals.append(n)
	return [pts, normals]


static func _circle_poly(c: Vector2, r: float, sides := 48) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in sides:
		var t := TAU * i / sides
		pts.append(c + Vector2(cos(t), sin(t)) * r)
	return pts


## Which way a pocket opens to the table.
static func _mouth(c: Vector2) -> Vector2:
	return Vector2(-signf(c.x), 0.0 if absf(c.y) < 0.3 else -signf(c.y)).normalized()


## Radius of the hole in the bed toward `out`. Where balls go in it is the kernel's
## circle; towards the facings, where none can reach, the edge runs on nearly straight
## across the mouth, as slates are cut, and passes under their feet.
static func _rim(c: Vector2, r: float, out: Vector2) -> float:
	var a := out.angle_to(_mouth(c))
	var across := r / (r + (0.010 if absf(c.y) < 0.3 else 0.0075))
	return r / pow(pow(absf(cos(a)), 2.6) + pow(absf(sin(a)) * across, 2.6), 1.0 / 2.6)


## The cloth rolling over the rounded edge of a pocket, where the bed reaches it. The
## roll gets thinner towards the facings, or its ends stick out beside them as horns.
## From there the cloth goes on down the slate.
static func _lip(st: SurfaceTool, c: Vector2, r: float, bed: Vector2) -> void:
	const SIDES := 96
	const STEPS := 5
	var mouth := _mouth(c)
	var at := func(i: float, k: int) -> Array:   # point, normal
		var out := Vector2.from_angle(TAU * i / SIDES)
		var a := PI * 0.5 * mini(k, STEPS) / STEPS
		var wide := lerpf(POCKET_LIP, 0.0012, smoothstep(PI / 6.0, PI / 3.0, absf(out.angle_to(mouth))))
		var p := (c + out * (_rim(c, r, out) - wide * sin(a))).clamp(-bed, bed)
		return [Vector3(p.x, p.y, -wide * (1.0 - cos(a)) if k <= STEPS else -CLOTH_DROP), Vector3(-out.x * sin(a), -out.y * sin(a), cos(a))]
	var on_bed := func(i: float) -> bool:
		var out := Vector2.from_angle(TAU * i / SIDES)
		var p := c + out * _rim(c, r, out)
		return absf(p.x) < bed.x and absf(p.y) < bed.y
	for i in SIDES:
		var i0 := float(i)
		var i1 := i + 1.0
		if not on_bed.call(i0) and not on_bed.call(i1):
			continue
		if on_bed.call(i0) != on_bed.call(i1):   # stop where the edge of the bed does
			var yes := i0 if on_bed.call(i0) else i1
			var no := i1 if on_bed.call(i0) else i0
			for n in 12:
				var half := (yes + no) * 0.5
				if on_bed.call(half):
					yes = half
				else:
					no = half
			if on_bed.call(i0):
				i1 = yes
			else:
				i0 = yes
		for k in STEPS + 1:
			var q := [at.call(i0, k), at.call(i1, k), at.call(i1, k + 1), at.call(i0, k + 1)]
			_tri(st, q[0][0], q[1][0], q[2][0], q[0][1], q[1][1], q[2][1])
			_tri(st, q[0][0], q[2][0], q[3][0], q[0][1], q[2][1], q[3][1])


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


## extrude 2-D polygons (kernel XY) from z0 to z1 into `st`, the upright sides into
## `walls` when given
static func _extrude(st: SurfaceTool, polys: Array, z0: float, z1: float, walls: SurfaceTool = null) -> void:
	var side := walls if walls else st
	for poly in polys:
		var idx := Geometry2D.triangulate_polygon(poly)
		for i in range(0, idx.size(), 3):
			var p0: Vector2 = poly[idx[i]]
			var p1: Vector2 = poly[idx[i + 1]]
			var p2: Vector2 = poly[idx[i + 2]]
			for p in [p0, p2, p1]:
				st.set_uv(p)
				st.add_vertex(Vector3(p.x, p.y, z1))
		var n: int = poly.size()
		for i in n:
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % n]
			side.add_vertex(Vector3(a.x, a.y, z0)); side.add_vertex(Vector3(b.x, b.y, z0)); side.add_vertex(Vector3(b.x, b.y, z1))
			side.add_vertex(Vector3(a.x, a.y, z0)); side.add_vertex(Vector3(b.x, b.y, z1)); side.add_vertex(Vector3(a.x, a.y, z1))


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
	_cushion_cloth = _cloth.duplicate()   # shares the weave
	_cloth.set_shader_parameter("chalked", Vector2(w, l) * 0.5)
	_cloth.set_shader_parameter("wear", preload("res://assets/table/wear.png"))
	_cloth.set_shader_parameter("worn", WORN)
	set_cloth_color(cloth_color)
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
		var hole := PackedVector2Array()
		for k in 96:
			var out := Vector2.from_angle(TAU * k / 96)
			hole.append(pockets[i] + out * _rim(pockets[i], pocket_r[i], out))
		bed_holes.append(hole)
	var bst := SurfaceTool.new()
	bst.begin(Mesh.PRIMITIVE_TRIANGLES)
	bst.set_smooth_group(-1)   # flat normals: no shading bleed across big triangles
	var wst := SurfaceTool.new()   # inside the pockets the bed is as black and as deep as the liners
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)
	wst.set_smooth_group(-1)
	var bx := w * 0.5 + FACING_END   # no farther than the ends of the cushions, or its corners show
	var by := l * 0.5 + FACING_END
	_extrude(bst, _cut(_rect_poly(-bx, -by, bx, by), bed_holes), -0.17, 0.0, wst)
	_commit(bst, parent, _cloth)
	var lip := SurfaceTool.new()
	lip.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pockets.size():
		_lip(lip, pockets[i], pocket_r[i], Vector2(bx, by))
	var lm := MeshInstance3D.new()
	lm.mesh = lip.commit()
	lm.material_override = _cushion_cloth
	parent.add_child(lm)
	_commit(wst, parent, liner_material())

	# 2) cushions: one continuous rubber strip per rail, swept along the
	# kernel's nose polyline facing -> jaw arc -> rail -> jaw arc -> facing (the
	# arcs are tangent, so the polyline is smooth). Everything behind the nose
	# is clamped to the rail's back line, so no block pokes out at a pocket.
	var back_d := CUSHION_DEPTH + 0.004
	var rise := cushion_top + 0.0006 - (nose_h + CUSHION_EDGE)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for chain in _rail_chains(table):
		_sweep_chain(st, chain, nose_h, back_d, rise)
	var cm := MeshInstance3D.new()
	cm.mesh = st.commit()
	cm.material_override = _cushion_cloth
	parent.add_child(cm)
	var sst := SurfaceTool.new()
	sst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for chain in _rail_chains(table):
		_foot_shadow(sst, chain, pockets, pocket_r)
	var sm := MeshInstance3D.new()
	sm.mesh = sst.commit()
	var shade := StandardMaterial3D.new()
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.vertex_color_use_as_albedo = true
	shade.cull_mode = BaseMaterial3D.CULL_DISABLED
	shade.render_priority = -1        # under the balls' own shadows
	sm.material_override = shade
	sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sm)
	_built.assign(parent.get_children().slice(-5))
	use_lit(_lit_on)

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

		# 5) apron, legs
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
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca := 1.0, cb := 1.0, cc := 1.0) -> void:
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		var tv := b; b = c; c = tv
		var tn := nb; nb = nc; nc = tn
		var tc := cb; cb = cc; cc = tc
	# the weave seen from above; down a front it would smear, so height counts too
	st.set_color(Color(ca, ca, ca)); st.set_normal(na); st.set_uv(Vector2(a.x + a.z, a.y + a.z)); st.add_vertex(a)
	st.set_color(Color(cb, cb, cb)); st.set_normal(nb); st.set_uv(Vector2(b.x + b.z, b.y + b.z)); st.add_vertex(b)
	st.set_color(Color(cc, cc, cc)); st.set_normal(nc); st.set_uv(Vector2(c.x + c.z, c.y + c.z)); st.add_vertex(c)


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
							var om := Vector2((p2 - p1).y, -(p2 - p1).x).normalized()
							var from := (q - p1).dot(om)
							free = q.lerp(free, minf(1.0, (FACING_END - from) / ((free - p1).dot(om) - from)))
							var c: Vector2 = arc[0]
							var a0 := (q - c).angle()
							var sw := wrapf((e - c).angle() - a0, -PI, PI)
							var out: Array = []
							for i in FACING_STEPS:
								out.append(free.lerp(q, float(i) / FACING_STEPS))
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


## A profile normal in space, leaning up by `lift`: the bright bed lights the front
## of a cushion from below, which the renderer does not work out, and without it the
## front is a black band.
static func _bend(out: Vector2, n: Vector2, lift: float) -> Vector3:
	return Vector3(out.x * n.x, out.y * n.x, n.y + lift * absf(n.x)).normalized()


## Where the foot of a cushion stands: well behind the nose along the rail, but almost
## under it along a pocket facing, whose cut is close to upright (upright at the side
## pockets, a little back at the corners). Rail and facing feet meet in a corner.
static func _feet(P: Array[Vector2], p1: Vector2, om: Vector2) -> Array[Vector2]:
	var n := P.size()
	var feet: Array[Vector2] = []
	for i in n:
		var near := i < n / 2
		var a := P[0] if near else P[n - 2]
		var f := ((P[1] if near else P[n - 1]) - a).normalized()
		var fo := Vector2(f.y, -f.x)
		var back := CORNER_CUT if absf(fo.dot(om)) > 0.4 else SIDE_CUT
		var on_rail := (P[i] - p1).dot(om) < 1e-5
		var v := P[i] + (om * CUSHION_UNDERCUT if on_rail else fo * back)
		if (v - p1).dot(om) < CUSHION_UNDERCUT - 1e-6 or (v - a).dot(fo) < back - 1e-6:
			var corner: Variant = Geometry2D.line_intersects_line(p1 + om * CUSHION_UNDERCUT, om.orthogonal(), a + fo * back, f)
			if corner != null:
				v = corner
		var past := (v - p1).dot(om) - FACING_END
		if past > 0.0:
			v -= f * (past / f.dot(om))       # ends where the nose does
		feet.append(v)
	return feet


## The dark line where a cushion meets the bed: no light gets in under the nose.
static func _foot_shadow(st: SurfaceTool, chain: Dictionary, holes: Array[Vector2], radius: Array[float]) -> void:
	var P: Array[Vector2] = []
	for q in chain["pts"]:
		if P.is_empty() or P[P.size() - 1].distance_to(q) > 1e-6:
			P.append(q)
	var n := P.size()
	var om: Vector2 = chain["out_main"]
	var rows: Array = [_feet(P, chain["p1"], om), P, []]
	for i in n:
		var t := (P[min(i + 1, n - 1)] - P[max(i - 1, 0)]).normalized()
		rows[2].append(P[i] - Vector2(t.y, -t.x) * 0.016)
	var dark := [0.62, 0.30, 0.0]
	for i in n - 1:
		for k in 2:
			for c in [[i, k], [i + 1, k], [i + 1, k + 1], [i, k], [i + 1, k + 1], [i, k + 1]]:
				var v: Vector2 = rows[c[1]][c[0]]
				var alpha: float = dark[c[1]]
				for h in holes.size():       # nothing to fall on over a pocket
					alpha *= smoothstep(radius[h], radius[h] + 0.004, v.distance_to(holes[h]))
				st.set_color(Color(0, 0, 0, alpha))
				st.add_vertex(Vector3(v.x, v.y, 0.0005))


## How much of the rise to the rail the top has made, `t` of the way back: the cloth
## bulges over the rubber, steep at the nose and level at the rail.
static func _bulge(t: float) -> float:
	return 1.0 - pow(1.0 - t, 3.0)


## The front of one strip, and the top from there back to the rail. The top climbs by
## `rise` to the rail, so at the pockets the facings grow taller.
static func _sweep_chain(st: SurfaceTool, chain: Dictionary, nose_h: float, back_d: float, rise: float) -> void:
	var raw: Array = chain["pts"]
	var P: Array[Vector2] = []
	for q in raw:
		if P.is_empty() or P[P.size() - 1].distance_to(q) > 1e-6:
			P.append(q)
	var n := P.size()
	if n < 2:
		return
	var prof := cushion_profile(nose_h)
	var pts: Array[Vector2] = prof[0]
	var normals: Array[Vector2] = prof[1]
	var m := pts.size()
	var p1: Vector2 = chain["p1"]
	var om: Vector2 = chain["out_main"]
	var rings: Array = []
	var outs: Array = []
	var backs: Array[Vector3] = []
	var feet := _feet(P, p1, om)
	for i in n:
		var t := (P[min(i + 1, n - 1)] - P[max(i - 1, 0)]).normalized()
		var o := Vector2(t.y, -t.x)            # away from the playing area
		var ring: Array[Vector3] = []
		for pr in pts:
			var v: Vector2 = P[i] + o * pr.x if pr.y > 0.0 else feet[i]
			var deep := (v - p1).dot(om)
			if deep > back_d:
				v -= om * (deep - back_d)          # never behind the rail's back line
			var up := rise * _bulge(clampf(deep / back_d, 0.0, 1.0)) if pr.y > nose_h else 0.0
			ring.append(Vector3(v.x, v.y, pr.y + up if pr.y > 0.0 else 0.0))
		rings.append(ring)
		outs.append(o)
		var f := Vector2(ring[m - 1].x, ring[m - 1].y)
		f += om * (back_d - (f - p1).dot(om))
		backs.append(Vector3(f.x, f.y, nose_h + CUSHION_EDGE + rise))
	for i in n - 1:
		var A: Array = rings[i]
		var B: Array = rings[i + 1]
		var oa: Vector2 = outs[i]
		var ob: Vector2 = outs[i + 1]
		for k in m - 1:
			var lift := 0.42 if k == 0 else 0.62   # darker towards the foot
			# a facing stands upright, the rail front leans over the bed into its own shade
			var ra := smoothstep(0.75, 1.0, oa.dot(om))
			var rb := smoothstep(0.75, 1.0, ob.dot(om))
			var na := _bend(oa, Vector2.LEFT.lerp(normals[k], ra) if k < 2 else normals[k], lift)
			var nb := _bend(ob, Vector2.LEFT.lerp(normals[k], rb) if k < 2 else normals[k], lift)
			var na1 := _bend(oa, normals[k + 1], 0.62)
			var nb1 := _bend(ob, normals[k + 1], 0.62)
			var dim := 1.0 - clampf(normals[k].y, 0.0, 1.0)
			var dim1 := 1.0 - clampf(normals[k + 1].y, 0.0, 1.0)
			var ca := lerpf(1.0, FRONT_SHADE, ra * dim)
			var cb := lerpf(1.0, FRONT_SHADE, rb * dim)
			var ca1 := lerpf(1.0, FRONT_SHADE, ra * dim1)
			var cb1 := lerpf(1.0, FRONT_SHADE, rb * dim1)
			_tri(st, A[k], B[k], B[k + 1], na, nb, nb1, ca, cb, cb1)
			_tri(st, A[k], B[k + 1], A[k + 1], na, nb1, na1, ca, cb1, ca1)
		for k in TOP_STEPS:
			var q: Array = []
			for c in [[A[m - 1], backs[i], k], [B[m - 1], backs[i + 1], k], [B[m - 1], backs[i + 1], k + 1], [A[m - 1], backs[i], k + 1]]:
				var v: Vector3 = c[0].lerp(c[1], float(c[2]) / TOP_STEPS)
				var deep := clampf((Vector2(v.x, v.y) - p1).dot(om) / back_d, 0.0, 1.0)
				if c[2] > 0:
					v.z = nose_h + CUSHION_EDGE + rise * _bulge(deep)
				var slope := 3.0 * pow(1.0 - deep, 2.0) * rise / back_d
				q.append([v, Vector3(-om.x * slope, -om.y * slope, 1.0).normalized()])
			_tri(st, q[0][0], q[1][0], q[2][0], q[0][1], q[1][1], q[2][1])
			_tri(st, q[0][0], q[2][0], q[3][0], q[0][1], q[2][1], q[3][1])
	# close the ends where they meet the casting, with a wall that runs back inside the
	# rubber: anything past the end itself shows in the pocket
	for e in [0, n - 1]:
		var inward := om.orthogonal()
		if inward.dot(P[n / 2] - P[e]) < 0.0:
			inward = -inward
		var nc := Vector3(om.x, om.y, 0.0)
		for k in m - 1:
			var q: Array[Vector3] = [rings[e][k], rings[e][k + 1]]
			for v: Vector3 in [q[1], q[0]]:
				q.append(v + Vector3(inward.x, inward.y, 0.0) * 0.03)
			_tri(st, q[0], q[1], q[2], nc, nc, nc)
			_tri(st, q[0], q[2], q[3], nc, nc, nc)
