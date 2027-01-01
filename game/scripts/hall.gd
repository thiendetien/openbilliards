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


var _house: Array[ShaderMaterial] = []

## The finer pictures the Ultra level has of this hall, or the ones every level has.
func fine(on: bool) -> void:
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override as ShaderMaterial
		var now: Texture2D = m.get_shader_parameter("picture") if m else null
		if now == null:
			continue
		if not m.has_meta("coarse"):
			m.set_meta("coarse", now.resource_path)
		var from: String = m.get_meta("coarse")
		var better := "%s%s_%s" % [TableBuilder.FINE, from.get_base_dir().get_file(), from.get_file()]
		m.set_shader_parameter("picture", load(better if on and ResourceLoader.exists(better) else from))


## The lights of the house turned down round the table, 1: as they are.
func dusk(house: float) -> void:
	if _house.is_empty():
		for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
			for i in mi.get_surface_override_material_count():
				var m := mi.get_active_material(i) as ShaderMaterial
				if m and m.shader.resource_path.ends_with("film_hall.gdshader") and not m in _house:
					_house.append(m)
	for m in _house:
		m.set_shader_parameter("house", house)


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


## The material of a closed hall made in Blender (film_hall.gdshader). `picture`: its light, as
## bright as `bright` (studio_pack.py); "": what has its light at its corners. `haze`: of its air.
## `low`, `high`: the box that stands for its walls, for what mirrors them.
static func baked(dir: String, picture: String, bright: float, haze: Vector3, low: Vector3, high: Vector3) -> ShaderMaterial:
	var m := film(dir, "res://shaders/film_hall.gdshader")
	m.set_shader_parameter("closed", true)
	m.set_shader_parameter("room_low", low)
	m.set_shader_parameter("room_high", high)
	m.set_shader_parameter("haze", haze)
	if picture == "":
		m.set_shader_parameter("per_vertex", true)
		m.set_shader_parameter("art", load(dir + "art.webp"))
	else:
		m.set_shader_parameter("picture", load(dir + picture + ".webp"))
		m.set_shader_parameter("bright", bright)
	return m


## What shines by itself.
static func lit(light: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = light
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Carpet pile: grey noise over a faint check, with mipmaps.
static func weave() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_L8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for y in 256:
		for x in 256:
			var v := 0.5 + rng.randf_range(-0.32, 0.32) + (0.08 if ((x >> 2) + (y >> 2)) % 2 == 0 else -0.08)
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
