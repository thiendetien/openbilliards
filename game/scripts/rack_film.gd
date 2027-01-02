# Copyright (c) 2026 Bida Sim fork authors.
#
# rack_film.gd — the thin black template the rack is set on: a strip of plastic with a
# small window under every ball, open in the middle. One and the same for nine balls and for
# ten: nine use the point at the back, ten the two wings. Only drawn; the balls do not feel it.
class_name RackFilm
extends MeshInstance3D

const SIZE := Vector2(0.24, 0.27)  # of the sheet it is drawn on (rack_film.gdshader) [m]
const MIDDLE := 0.099              # from the front ball to the middle of that sheet [m]
const ABOVE := 0.0003              # the cloth; the shadows of the balls lie at 0.6 mm
const PRINT := "POOL CHAMPIONSHIP"
# the printed words: where, and which way they run (from the front ball, towards the back)
const WORDS := [
	[Vector2(0.0143, 0.0248), -60.0], [Vector2(0.0715, 0.1238), -60.0], [Vector2(0.0572, 0.1485), 0.0],
	[Vector2(0.0143, 0.1733), 60.0],
]


func _init() -> void:
	var sheet := QuadMesh.new()
	sheet.size = SIZE
	sheet.center_offset = Vector3(0, MIDDLE, 0)
	mesh = sheet
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/rack_film.gdshader")
	m.render_priority = -3             # under the shadows of the balls and the cushions
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	TableBuilder.on_cloth.append(m)
	for w in WORDS:
		for side in [1.0, -1.0]:
			var l := Label3D.new()
			l.text = PRINT
			l.font = UiKit.TITLE
			l.font_size = 48
			l.pixel_size = 0.0042 / 48.0
			l.modulate = Color(0.50, 0.50, 0.50)
			l.outline_size = 0
			l.render_priority = -2
			l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			l.position = Vector3(w[0].x * side, w[0].y, 0.00005)
			l.rotation = Vector3(0, 0, deg_to_rad(-w[1] * side))
			add_child(l)


## Under a fresh rack of nine or ten; fifteen are racked without it. (rack.rs: straight behind
## the 1 stands the 2 of nine balls, last, and the 10 of ten, in the middle.)
func under(ids: Array, nodes: Array) -> void:
	visible = ids.size() in [10, 11]           # with the cue ball
	if visible:
		lay(nodes[ids.find(1)].position, nodes[ids.find(10 if ids.has(10) else 2)].position)


## Under the rack: `front` is its first ball, `back` one straight behind it (kernel metres).
func lay(front: Vector3, back: Vector3) -> void:
	position = Vector3(front.x, front.y, ABOVE)
	rotation = Vector3(0, 0, Vector2(back.x - front.x, back.y - front.y).angle() - PI * 0.5)
	visible = true
