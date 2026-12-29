# Copyright (c) 2026 Bida Sim fork authors.
#
# studio.gd — the first hall: a dark television studio. Everything in it, light
# included, is made by tools/blender/studio.py; here it only gets its materials.
class_name Studio
extends Node3D

const HIDE_RIG := 1.79                     # the underside of its lamp above the floor: from higher up it hides the table
const EXPOSURE := 1.5                      # over the light as it was baked (studio_pack.py stores it lifted)
const STANDS := 0.40                       # the rows of seats stay in the dark behind the table
const PRINTS := "res://assets/studio/%s.webp"
const BACKDROP := Color(0.0045, 0.0060, 0.0115)

var _rig: Array[Node3D] = []


func _ready() -> void:   # origin: the floor under the middle of the table
	var set_scene: Node3D = (load("res://assets/studio/studio.glb") as PackedScene).instantiate()
	add_child(set_scene)
	var art := shown(PRINTS % "art", true, EXPOSURE)
	var stage := shown(PRINTS % "floor", false, EXPOSURE / 6.0)
	stage.set_shader_parameter("grain", ArenaRoom.weave())
	stage.set_shader_parameter("grain_scale", 1.7)
	stage.set_shader_parameter("sheen", 1.0)
	var dress := {
		"floor": stage, "stands": shown(PRINTS % "stands", false, EXPOSURE * STANDS / 3.5), "curtains": shown(PRINTS % "curtains", false, EXPOSURE * 0.75 / 1.6),
		"rigging": art, "furniture": art, "rig": art, "seats": shown(PRINTS % "art", true, EXPOSURE * STANDS),
		"panels": lit(Color(1.75, 1.70, 1.62)), "lenses": lit(Color(3.2, 2.7, 1.9)), "beams": beam(),
	}
	for id: String in dress:
		var mi := set_scene.find_child(id, true, false) as MeshInstance3D
		mi.material_override = dress[id]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if id in ["rig", "panels"]:
			_rig.append(mi)


## From above, the lamp and the screens would hide the table. `height` above the floor.
func seen_from(height: float) -> void:
	for n in _rig:
		n.visible = height < HIDE_RIG


static func shown(picture: String, per_vertex: bool, gain: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/studio.gdshader")
	m.set_shader_parameter("picture", load(picture))
	m.set_shader_parameter("per_vertex", per_vertex)
	m.set_shader_parameter("gain", gain)
	return m


static func lit(light: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = light
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func beam() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/studio_glow.gdshader")
	return m
