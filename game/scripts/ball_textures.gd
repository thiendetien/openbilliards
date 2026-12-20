# Copyright (c) 2026 Bida Sim fork authors.
#
# ball_textures.gd — paints the numbered ball textures once at startup in an
# offscreen SubViewport (no image assets to license). Layout matches
# SphereMesh's equirectangular UVs: u around the equator, v pole to pole, so
# a circle drawn on the equator stays round on the ball. Two number spots
# per ball (u = 0.25 and 0.75), stripes as a band across v 0.28–0.72.
class_name BallTextures
extends RefCounted

const COLORS := {
	1: Color(0.98, 0.76, 0.04), 2: Color(0.04, 0.18, 0.70), 3: Color(0.82, 0.06, 0.05),
	4: Color(0.32, 0.09, 0.52), 5: Color(0.98, 0.42, 0.04), 6: Color(0.02, 0.42, 0.17),
	7: Color(0.42, 0.06, 0.05), 8: Color(0.02, 0.02, 0.02), 9: Color(0.98, 0.76, 0.04),
	10: Color(0.04, 0.18, 0.70), 11: Color(0.82, 0.06, 0.05), 12: Color(0.32, 0.09, 0.52),
	13: Color(0.98, 0.42, 0.04), 14: Color(0.02, 0.42, 0.17), 15: Color(0.42, 0.06, 0.05),
}
const IVORY := Color(0.96, 0.95, 0.89)
const W := 512
const H := 256


static func _circle(r: float, color: Color) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(r))
	sb.anti_aliasing = true
	p.add_theme_stylebox_override("panel", sb)
	p.size = Vector2(r * 2, r * 2)
	return p


static func _paint(root: Control, id: int) -> void:
	var base := ColorRect.new()
	base.size = Vector2(W, H)
	base.color = IVORY if (id == 0 or id >= 9) else COLORS[id]
	root.add_child(base)
	if id >= 9:
		var band := ColorRect.new()
		band.position = Vector2(0, H * 0.28)
		band.size = Vector2(W, H * 0.44)
		band.color = COLORS[id]
		root.add_child(band)
	if id == 0:
		# cue ball: small red measle dots so spin reads, like practice balls
		for u in [0.0, 0.25, 0.5, 0.75]:
			var dot := _circle(9, Color(0.8, 0.08, 0.08))
			dot.position = Vector2(W * u + W * 0.125 - 9, H * 0.5 - 9)
			root.add_child(dot)
		for v in [0.12, 0.88]:
			var dot2 := _circle(9, Color(0.8, 0.08, 0.08))
			dot2.position = Vector2(W * 0.5 - 9, H * v - 9)
			root.add_child(dot2)
		return
	for u in [0.25, 0.75]:
		var c := _circle(34, IVORY)
		c.position = Vector2(W * u - 34, H * 0.5 - 34)
		root.add_child(c)
		var lbl := Label.new()
		lbl.text = str(id)
		lbl.add_theme_font_size_override("font_size", 40 if id < 10 else 34)
		lbl.add_theme_color_override("font_color", Color(0.05, 0.05, 0.05))
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.size = Vector2(68, 68)
		lbl.position = Vector2(W * u - 34, H * 0.5 - 34)
		root.add_child(lbl)


## Returns { id: ImageTexture } for every id. Awaitable (needs one frame).
static func make(host: Node, ids: PackedInt32Array) -> Dictionary:
	var vps := {}
	for id in ids:
		var vp := SubViewport.new()
		vp.size = Vector2i(W, H)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		vp.transparent_bg = false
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
