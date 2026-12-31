# Copyright (c) 2026 Bida Sim fork authors.
#
# hall.gd — what the halls made in Blender have in common: every piece gets its material, and
# what hangs over the table is not there for a camera that has gone up among it.
class_name Hall
extends Node3D

const OPEN := 3.3              # a camera this high above the floor looks through the ceiling [m]

var _over := {}                # what hangs there: from how high up it is gone


## `dress`: a material for each piece, by name. `over`: the pieces above the table, and the
## height of the camera at which each goes.
func wear(set_scene: Node3D, dress: Dictionary, over: Dictionary) -> void:
	add_child(set_scene)
	for id: String in dress:
		var mi := set_scene.find_child(id, true, false) as MeshInstance3D
		mi.material_override = dress[id]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if over.has(id):
			_over[mi] = over[id]


## `height` of the camera above the floor.
func seen_from(height: float) -> void:
	for mi: MeshInstance3D in _over:
		mi.visible = height < _over[mi]


static var _develop: ImageTexture3D
static var _around := {}       # folder of a hall: what it looks like from its middle

static func _squares(file: String) -> Array[Image]:
	var strip: Image = load(file)
	var n := strip.get_width()
	var out: Array[Image] = []
	for i in strip.get_height() / n:
		out.append(strip.get_region(Rect2i(0, i * n, n, n)))
	return out


## A material that shows the light Blender worked out as Blender does (film.gdshaderinc);
## what shines mirrors the hall in `dir`. Both pictures come from tools/film.gd.
static func film(dir: String, shader: String) -> ShaderMaterial:
	if _develop == null:
		var slices := _squares("res://assets/street/film.res")
		_develop = ImageTexture3D.new()
		_develop.create(slices[0].get_format(), slices[0].get_width(), slices[0].get_width(), slices.size(), false, slices)
	if not _around.has(dir):
		var faces := _squares(dir + "seen.res")
		for f in faces:
			f.generate_mipmaps()
		_around[dir] = Cubemap.new()
		_around[dir].create_from_images(faces)
	var m := ShaderMaterial.new()
	m.shader = load(shader)
	m.set_shader_parameter("film", _develop)
	m.set_shader_parameter("seen", _around[dir])
	return m
