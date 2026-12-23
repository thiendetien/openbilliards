# Copyright (c) 2026 Bida Sim fork authors.
#
# rack_film.gd — the thin yellow film the nine-ball rack is set on: a frame open in the
# middle, the balls standing on it and in it. Only drawn; the balls do not feel it.
class_name RackFilm
extends MeshInstance3D

# Outline from the middle of the front ball, towards the back of the rack [m], for balls
# of 57.15 mm: front point, wing, notch, back point; the other half mirrors it.
const FRONT := Vector2(0.0, -0.0286)
const WING := Vector2(0.103, 0.137)
const NOTCH := Vector2(0.034, 0.140)
const BACK := Vector2(0.0, 0.224)
const WIDE := 0.018                # of the strip
const RIM := 0.0045                # of the brighter line along both its edges
const ABOVE := 0.0003              # the cloth; the shadows of the balls lie at 0.6 mm


func _init() -> void:
	var line := PackedVector2Array([FRONT, WING, NOTCH, BACK, _other(NOTCH), _other(WING)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_band(st, line, 0.0, RIM, 1.0)
	_band(st, line, RIM, WIDE - RIM, 0.55)
	_band(st, line, WIDE - RIM, WIDE, 1.0)
	mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/cloth.gdshader")   # lit and shaded as the cloth is; no weave
	m.set_shader_parameter("tint", Color(0.50, 0.50, 0.11))
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	TableBuilder.on_cloth.append(m)


## Under the rack: `front` and `back` are its first and last ball (kernel metres).
func lay(front: Vector3, back: Vector3) -> void:
	position = Vector3(front.x, front.y, ABOVE)
	rotation = Vector3(0, 0, Vector2(back.x - front.x, back.y - front.y).angle() - PI * 0.5)
	visible = true


static func _other(p: Vector2) -> Vector2:
	return Vector2(-p.x, p.y)


## The part of the strip from `a` to `b` in from its outer edge.
static func _band(st: SurfaceTool, line: PackedVector2Array, a: float, b: float, light: float) -> void:
	var n := line.size()
	for i in n:
		var j := (i + 1) % n
		var p := [_inside(line, i, a), _inside(line, j, a), _inside(line, j, b), _inside(line, i, b)]
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_color(Color(light, light, light))
			st.set_normal(Vector3(0, 0, 1))
			st.set_uv(p[k])
			st.add_vertex(Vector3(p[k].x, p[k].y, 0.0))


## Corner `i` moved in, so both its edges are `d` away from where they were.
static func _inside(line: PackedVector2Array, i: int, d: float) -> Vector2:
	var n := line.size()
	var u := line[i - 1 if i > 0 else n - 1].direction_to(line[i]).orthogonal()
	var v := line[i].direction_to(line[(i + 1) % n]).orthogonal()
	return line[i] - (u + v) * d / (1.0 + u.dot(v))
