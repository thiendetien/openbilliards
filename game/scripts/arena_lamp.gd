# Copyright (c) 2026 Bida Sim fork authors.
#
# arena_lamp.gd — the tournament table lamp: one big rectangular LED frame about
# the size of the table, hung over it. Built in KERNEL space (z-up, long side
# along y): a dark shell, a glowing underside, four cables, and one area light
# as large as the frame, so the cloth is lit evenly and shadows stay soft.
class_name ArenaLamp
extends Node3D

const HEIGHT := 1.05                       # underside above the cloth [m]
const HALF := Vector2(0.80, 1.42)          # outer half size (x, y) [m]
const BAR := 0.17                          # width of the frame's bars [m]
const THICK := 0.05
const CORNER := 0.14                       # outer corner radius [m]
const LIP := 0.012                         # dark edge round the glowing panel
const LIGHT_COLOR := Color(1.0, 0.975, 0.94)   # neutral white, ~5000 K

var light: AreaLight3D
var _shell: Array[MeshInstance3D] = []


func _ready() -> void:
	position = Vector3(0, 0, HEIGHT)
	var shell := StandardMaterial3D.new()
	shell.albedo_color = Color(0.035, 0.036, 0.04)
	shell.roughness = 0.45
	shell.metallic = 0.4
	shell.cull_mode = BaseMaterial3D.CULL_DISABLED
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.6, 1.58, 1.54)
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED

	var outer := _ring(0.0)
	var inner := _ring(BAR)
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	body.set_smooth_group(-1)
	_band(body, outer, 0.0, inner, 0.0)            # underside (the panel sits below it)
	_band(body, outer, THICK, inner, THICK)        # top
	_band(body, outer, 0.0, outer, THICK)          # outer wall
	_band(body, inner, 0.0, inner, THICK)          # inner wall
	body.generate_normals()
	_add(body.commit(), shell)
	var panel := SurfaceTool.new()
	panel.begin(Mesh.PRIMITIVE_TRIANGLES)
	_band(panel, _ring(LIP), -0.002, _ring(BAR - LIP), -0.002)
	_add(panel.commit(), glow)

	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var cm := CylinderMesh.new()
			cm.top_radius = 0.002
			cm.bottom_radius = 0.002
			cm.height = 1.5
			cm.radial_segments = 6
			var cable := _add(cm, shell)
			cable.rotation.x = PI * 0.5
			cable.position = Vector3(sx * (HALF.x - BAR * 0.5), sy * (HALF.y - 0.35), THICK + 0.75)

	light = AreaLight3D.new()                      # shines along its local -z = down
	light.area_size = HALF * 2.0
	light.area_range = 3.2
	light.light_color = LIGHT_COLOR
	light.light_energy = 6.5
	light.light_specular = 0.3
	# No shadow map: a soft one took over two thirds of a frame. The balls, the cushions
	# and the cue darken the cloth themselves (main.gd, table_builder.gd, cloth.gdshader).
	light.shadow_enabled = false
	light.position.z = -0.01
	add_child(light)


## The fixture only (the light itself always stays on).
func set_shell_visible(on: bool) -> void:
	for m in _shell:
		m.visible = on


func _add(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_shell.append(mi)
	return mi


## Rounded rectangle, `inset` metres inside the frame's outer edge.
static func _ring(inset: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var h := HALF - Vector2(inset, inset)
	var r: float = max(CORNER - inset, 0.02)
	for q in 4:
		var c := Vector2((h.x - r) * (1.0 if q == 0 or q == 3 else -1.0), (h.y - r) * (1.0 if q < 2 else -1.0))
		for i in 9:
			pts.append(c + Vector2.from_angle((q + i / 8.0) * PI * 0.5) * r)
	return pts


static func _band(st: SurfaceTool, a: PackedVector2Array, za: float, b: PackedVector2Array, zb: float) -> void:
	var n := a.size()
	for i in n:
		var j := (i + 1) % n
		var a0 := Vector3(a[i].x, a[i].y, za)
		var a1 := Vector3(a[j].x, a[j].y, za)
		var b0 := Vector3(b[i].x, b[i].y, zb)
		var b1 := Vector3(b[j].x, b[j].y, zb)
		for v in [a0, a1, b1, a0, b1, b0]:
			st.add_vertex(v)
