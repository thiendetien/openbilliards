# Copyright (c) 2026 Bida Sim fork authors.
#
# aim_guide.gd — the aiming aids, each switched on its own in the settings: the line
# to the contact, the ghost ball there, and the way both balls leave it. All of it is
# the kernel's own run of the shot (PoolSim.preview), so throw, swerve and draw are in.
class_name AimGuide
extends Node3D

const WIDTH := 0.004
const TRACK_WIDTH := 0.007  # these run across the view from behind the cue: seen thinner
const LIFT := 0.0012        # above the cloth [m]
const SHORT := 0.30         # tracking lines on "Ngắn" [m]
const SPEED := 2.5          # a medium shot: the real speed is only known at the strike
const AIDS := {"line": "Tia ngắm", "ghost": "Bi ma", "track": "Đường bi chạy"}
const ON_OFF := [[false, "Tắt"], [true, "Bật"]]
const TRACKS := [["off", "Tắt"], ["short", "Ngắn"], ["long", "Dài"]]

var main: Node3D
var _lines := MeshInstance3D.new()
var _ghost := MeshInstance3D.new()
var _dirty := true


func _init(p_main: Node3D) -> void:
	main = p_main


func _ready() -> void:
	_lines.mesh = ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	_lines.material_override = m
	var ball := SphereMesh.new()
	ball.radius = main.ball_r
	ball.height = main.ball_r * 2.0
	_ghost.mesh = ball
	var rim := Shader.new()   # clear in the middle, so the real ball shows through
	rim.code = """shader_type spatial;
render_mode unshaded, shadows_disabled;
void fragment() {
	ALBEDO = vec3(1.0);
	ALPHA = mix(0.12, 0.75, pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0));
}"""
	var glass := ShaderMaterial.new()
	glass.shader = rim
	_ghost.material_override = glass
	for n in [_lines, _ghost]:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)


static func options(aid: String) -> Array:
	return TRACKS if aid == "track" else ON_OFF


## The aim or a setting moved: redrawn once, on the next frame.
func changed() -> void:
	_dirty = true


## A hotkey: the next choice of one aid. Returns what to tell the player.
func toggle(aid: String) -> String:
	var all := options(aid)
	var now := 0
	for i in all.size():
		if all[i][0] == GameSettings.read("aim/" + aid):
			now = i
	var next: Array = all[(now + 1) % all.size()]
	GameSettings.write("aim/" + aid, next[0])
	changed()
	return "%s: %s" % [AIDS[aid], next[1]]


func _process(_delta: float) -> void:
	if not _dirty or not visible:
		return
	_dirty = false
	(_lines.mesh as ImmediateMesh).clear_surfaces()
	_ghost.visible = false
	var line: bool = GameSettings.read("aim/line")
	var ghost: bool = GameSettings.read("aim/ghost")
	var track: String = GameSettings.read("aim/track")
	if not (line or ghost or track != "off"):
		return
	var v: float = main.power if main.shoot_style == "slider" else SPEED
	var p: PackedFloat64Array = main.sim.preview(v, main.phi, deg_to_rad(main._theta_deg()), main.spin_a, main.spin_b)
	if p.is_empty():
		return
	var hit := p[0] > 0.0
	var n := (p.size() - 1) / (6 if hit else 2)   # points in a path
	var way := _path(p, 0, n)
	var strips := []
	if line:
		strips.append([way, Color(1, 1, 1, 0.6), WIDTH])
	if hit:
		_ghost.position = Vector3(way[-1].x, way[-1].y, main.ball_r)
		_ghost.visible = ghost
		if track != "off":
			var most := SHORT if track == "short" else INF
			strips.append([_cut(_path(p, 1, n), most), Color(UiKit.GOLD, 0.9), TRACK_WIDTH])
			strips.append([_cut(_path(p, 2, n), most), Color(0.45, 0.8, 1.0, 0.85), TRACK_WIDTH])
	_draw(strips)


func _path(p: PackedFloat64Array, which: int, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var k := 1 + (which * n + i) * 2
		out.append(Vector2(p[k], p[k + 1]))
	return out


## The first `most` metres of a path.
func _cut(path: PackedVector2Array, most: float) -> PackedVector2Array:
	var out := PackedVector2Array([path[0]])
	for i in range(1, path.size()):
		var d := path[i - 1].distance_to(path[i])
		if d >= most:
			out.append(path[i - 1].move_toward(path[i], most))
			break
		out.append(path[i])
		most -= d
	return out


func _draw(strips: Array) -> void:
	var tris := []
	for s in strips:
		var path: PackedVector2Array = s[0]
		for i in range(1, path.size()):
			var a := path[i - 1]
			var b := path[i]
			if a.distance_to(b) < 1e-5:
				continue
			var side: Vector2 = (b - a).orthogonal().normalized() * s[2] * 0.5
			for q in [a - side, a + side, b + side, a - side, b + side, b - side]:
				tris.append([q, s[1]])
	if tris.is_empty():
		return
	var im := _lines.mesh as ImmediateMesh
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in tris:
		im.surface_set_color(t[1])
		im.surface_add_vertex(Vector3(t[0].x, t[0].y, LIFT))
	im.surface_end()
