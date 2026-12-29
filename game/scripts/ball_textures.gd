# Copyright (c) 2026 Bida Sim fork authors.
#
# ball_textures.gd — paints the numbered ball textures once at startup in an
# offscreen SubViewport (no image assets to license). Layout matches
# SphereMesh's equirectangular UVs: u around the equator, v pole to pole, so
# a circle drawn on the equator stays round on the ball. Two number spots
# per ball (u = 0.25 and 0.75). Tournament TV colours: pink 4/12, stripes are
# a colour band on a BLACK ball, the cue ball carries six black dots.
class_name BallTextures
extends RefCounted

# sampled from photos of a tournament set the player likes (sRGB). Nothing on them is pure
# white: the resin of the spots and of the cue ball is the colour of old ivory.
const COLORS := {
	1: Color8(255, 164, 14), 2: Color8(0, 68, 152), 3: Color8(210, 14, 28),
	4: Color8(240, 82, 98), 5: Color8(98, 54, 144), 6: Color8(0, 140, 98),
	7: Color8(176, 74, 32), 8: Color8(12, 11, 13),
}
const IVORY := Color8(234, 224, 178)
const CREAM := Color8(238, 224, 190)      # the cue ball
const BLACK := Color8(10, 10, 12)
const W := 1024
const H := 512


static var _halls := {}


## What the balls mirror of a hall (tools/hall_mirrors.gd).
static func hall(id: String) -> Cubemap:
	if not _halls.has(id):
		var strip: Image = (load("res://assets/halls/around_%s.webp" % id) as Texture2D).get_image()
		var n := strip.get_height()
		var faces: Array[Image] = []
		for i in 6:
			var f := strip.get_region(Rect2i(i * n, 0, n, n))
			f.generate_mipmaps()
			faces.append(f)
		var c := Cubemap.new()
		c.create_from_images(faces)
		_halls[id] = c
	return _halls[id]


static func _circle(r: float, color: Color) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(r))
	sb.corner_detail = 32
	sb.anti_aliasing = true
	p.add_theme_stylebox_override("panel", sb)
	p.size = Vector2(r * 2, r * 2)
	return p


static func _spot(root: Control, center: Vector2, r: float, color: Color) -> void:
	var c := _circle(r, color)
	c.position = center - Vector2(r, r)
	root.add_child(c)


static func _rect(root: Control, pos: Vector2, size: Vector2, color: Color) -> void:
	var p := ColorRect.new()
	p.position = pos
	p.size = size
	p.color = color
	root.add_child(p)


static func _paint(root: Control, id: int) -> void:
	if id == 0:
		# cue ball: four dots on the equator, one on each pole (a full-width
		# strip at the texture's edge is a disc on the sphere) — spin reads well
		_rect(root, Vector2.ZERO, Vector2(W, H), CREAM)
		for u in [0.125, 0.375, 0.625, 0.875]:
			_spot(root, Vector2(W * u, H * 0.5), 22, BLACK)
		_rect(root, Vector2.ZERO, Vector2(W, 22), BLACK)
		_rect(root, Vector2(0, H - 22), Vector2(W, 22), BLACK)
		return
	if id >= 9:
		_rect(root, Vector2.ZERO, Vector2(W, H), BLACK)
		_rect(root, Vector2(0, H * 0.295), Vector2(W, H * 0.41), COLORS[id - 8])
	else:
		_rect(root, Vector2.ZERO, Vector2(W, H), COLORS[id])
	for u in [0.25, 0.75]:
		var at := Vector2(W * u, H * 0.5)
		for k in 4:                    # where the resins meet they run into each other a little
			_spot(root, at, 74.0 - k * 1.7, Color(IVORY, 0.3))
		_spot(root, at, 68, IVORY)
		_spot(root, at, 62, BLACK)
		_spot(root, at, 51.5, IVORY)
		var n := Numeral.new()
		n.id = id
		n.position = at
		root.add_child(n)


## A number drawn the way it is engraved: one round-ended stroke, the same all along.
## Strokes in heights of the figure, y down, the middle at 0: [x, y] a point,
## [x, y, r, from, to] an arc in degrees (0 right, 90 down).
class Numeral extends Control:
	const TALL := 66.0
	const PEN := 11.0
	const STROKES := {
		0: [[[0, -0.22, 0.27, 180, 360], [0, 0.22, 0.27, 0, 180], [-0.27, -0.22]]],
		1: [[[-0.17, -0.34], [0.02, -0.48], [0.02, 0.48]], [[-0.17, 0.48], [0.21, 0.48]]],
		2: [[[0, -0.22, 0.27, 195, 395], [-0.27, 0.48], [0.29, 0.48]]],
		3: [[[-0.01, -0.25, 0.235, 205, 450], [-0.01, 0.215, 0.275, 285, 515]]],
		4: [[[0.12, 0.48], [0.12, -0.48], [-0.32, 0.2], [0.32, 0.2]]],
		5: [[[0.24, -0.48], [-0.19, -0.48], [-0.22, -0.02], [0.0, 0.19, 0.29, 226, 505]]],
		6: [[[0.12, -0.50], [0, 0.2, 0.28, 205, 565]]],
		7: [[[-0.28, -0.48], [0.27, -0.48], [-0.07, 0.48]]],
		8: [[[0, -0.26, 0.215, 90, 450]], [[0, 0.21, 0.275, -90, 270]]],
		9: [[[-0.12, 0.50], [0, -0.2, 0.28, 25, 385]]],
	}
	var id := 0

	func _draw() -> void:
		var up := id == 6 or id == 9           # with a mark under it to tell which it is
		var tall := TALL * (0.86 if up else (0.8 if id > 9 else 1.0))
		var at := Vector2(0.0, -8.0 if up else 0.0)
		if id > 9:
			_figure(floori(id / 10.0), at - Vector2(tall * 0.38, 0), tall)
			_figure(id % 10, at + Vector2(tall * 0.36, 0), tall)
		else:
			_figure(id, at, tall)
		if up:
			_stroke(_arc(Vector2.ZERO, 37.0, 62.0, 118.0), PEN * 0.85)

	func _figure(n: int, at: Vector2, tall: float) -> void:
		for s: Array in STROKES[n]:
			var way := PackedVector2Array()
			for p: Array in s:
				if p.size() == 2:
					way.append(at + Vector2(p[0], p[1]) * tall)
				else:
					way.append_array(_arc(at + Vector2(p[0], p[1]) * tall, p[2] * tall, p[3], p[4]))
			_stroke(way, PEN)

	func _arc(c: Vector2, r: float, from: float, to: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for k in 41:
			out.append(c + Vector2.from_angle(deg_to_rad(lerpf(from, to, k / 40.0))) * r)
		return out

	func _stroke(way: PackedVector2Array, pen: float) -> void:
		for i in way.size():
			draw_circle(way[i], pen * 0.5, BLACK)
			if i > 0:
				draw_line(way[i - 1], way[i], BLACK, pen)


const SHADOW := 1.12       # how far the dark under a ball reaches [ball radii]


## The dark on the cloth under a ball, kept under its belly so that from above none shows.
## A choice of looks: the lamp alone would throw a faint one to some 2.5 radii.
static func shadow() -> StandardMaterial3D:
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.92))
	g.set_color(1, Color(0, 0, 0, 0))
	for k in range(1, 12):
		var x := k / 12.0
		g.add_point(x, Color(0, 0, 0, 0.92 * pow(1.0 - smoothstep(0.0, 1.0, x), 1.2)))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 128
	t.height = 128
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = t
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m


## The balls' paint, a layer for each of `ids`. Awaitable (needs one frame).
static func make(host: Node, ids: PackedInt32Array) -> Texture2DArray:
	var vps := {}
	for id in ids:
		var vp := SubViewport.new()
		vp.size = Vector2i(W, H)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		vp.transparent_bg = false
		vp.msaa_2d = Viewport.MSAA_4X
		var root := Control.new()
		root.size = Vector2(W, H)
		vp.add_child(root)
		_paint(root, id)
		host.add_child(vp)
		vps[id] = vp
	await RenderingServer.frame_post_draw
	var layers: Array[Image] = []
	for id in ids:
		var img: Image = vps[id].get_texture().get_image()
		img.generate_mipmaps()
		layers.append(img)
		vps[id].queue_free()
	var out := Texture2DArray.new()
	out.create_from_images(layers)
	return out
