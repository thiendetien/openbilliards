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


## The colour each ball shows in the mirror of another, linear.
static func paints(ids: PackedInt32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for id in ids:
		var c: Color = CREAM if id == 0 else COLORS[id if id < 9 else id - 8]
		c = c.srgb_to_linear()
		out.append(Vector3(c.r, c.g, c.b))
	return out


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
		_spot(root, at, 61, BLACK)
		_spot(root, at, 53, IVORY)
		var lbl := Label.new()
		lbl.text = str(id)
		lbl.add_theme_font_size_override("font_size", 86 if id < 10 else 70)
		lbl.add_theme_color_override("font_color", BLACK)
		lbl.add_theme_color_override("font_outline_color", BLACK)
		lbl.add_theme_constant_override("outline_size", 4)   # heavier digits
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.size = Vector2(120, 120)
		lbl.position = at - Vector2(60, 64 if id == 6 or id == 9 else 60)
		root.add_child(lbl)
		if id == 6 or id == 9:         # which way up
			_rect(root, at + Vector2(-14, 34), Vector2(28, 6), BLACK)


## Returns { id: ImageTexture } for every id. Awaitable (needs one frame).
static func make(host: Node, ids: PackedInt32Array) -> Dictionary:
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
	var out := {}
	for id in vps:
		var img: Image = vps[id].get_texture().get_image()
		img.generate_mipmaps()
		out[id] = ImageTexture.create_from_image(img)
		vps[id].queue_free()
	return out
