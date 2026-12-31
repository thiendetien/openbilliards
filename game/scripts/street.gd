# Copyright (c) 2026 Bida Sim fork authors.
#
# street.gd — a small Vietnamese pool hall at night, its shutter rolled up on a street in
# the rain. Made by tools/blender/street.py, light included; here it gets its materials, as
# in studio.gd, and what moves: the rain, the drops on the road, two ceiling fans.
class_name Street
extends Hall

const HIDE_LAMP := 1.76                    # the mouths of the shades above the floor: from higher up they hide the table
const HIDE_FANS := 2.6
const BACKDROP := Color(0.0060, 0.0085, 0.0170)
const DIR := "res://assets/street/"
const BRIGHT := {"floor": 0.30, "room": 0.70, "road": 0.12, "shops": 1.5}      # studio_pack.py, street.py
const RAIN := [5.6, 6.7, 8.6, 11.0]        # sheets of it, this far along the street side [m]
const TURN := 1.9                          # of the fans [rad/s]

var _fans: Array[Node3D] = []


func _ready() -> void:   # origin: the floor under the middle of the table
	var set_scene: Node3D = (load(DIR + "street.glb") as PackedScene).instantiate()
	var things := _shown("")
	var outside := _shown("", true)
	outside.set_shader_parameter("dim", 0.22)
	var bikes := _shown("")
	bikes.set_shader_parameter("dim", 0.45)
	wear(set_scene, {
		"floor": _wet("floor", false), "road": _wet("road", true),
		"room": _shown("room"), "shops": _shown("shops", true),
		"furniture": things, "rods": things, "fan0": things, "fan1": things, "rig": things, "wires": outside, "bikes": bikes, "signs": things,
		"panels": Studio.lit(Color(2.3, 2.0, 1.5)),
	}, {"rig": HIDE_LAMP, "panels": HIDE_LAMP, "rods": HIDE_FANS, "fan0": HIDE_FANS, "fan1": HIDE_FANS})
	for i in 2:                            # each turns about its own rod
		var fan := set_scene.find_child("fan%d" % i, true, false) as MeshInstance3D
		var box := fan.get_aabb()
		var hub := Vector3(0.0, 2.95, [2.05, -2.75][i])
		var pin := Node3D.new()
		pin.position = hub
		set_scene.add_child(pin)
		fan.reparent(pin, false)
		fan.position = -hub
		fan.custom_aabb = AABB(hub - Vector3(0.75, 0.1, 0.75), Vector3(1.5, 0.2, 1.5)).merge(box)
		_fans.append(pin)
	for i in RAIN.size():
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/rain.gdshader")
		m.set_shader_parameter("seed", i * 17.3)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var wide := 5.0 + i * 1.5
		for c: Vector2 in [Vector2(-wide, -0.1), Vector2(wide, -0.1), Vector2(wide, 7.0), Vector2(-wide, -0.1), Vector2(wide, 7.0), Vector2(-wide, 7.0)]:
			st.set_uv(c)
			st.add_vertex(Vector3(c.x, c.y, -RAIN[i]))
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


static var _damp: ImageTexture

## Where it is wet: soft patches, large and small.
static func _noise() -> ImageTexture:
	if _damp == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.018
		n.fractal_octaves = 4
		var img := n.get_seamless_image(256, 256)
		img.convert(Image.FORMAT_L8)
		img.generate_mipmaps()
		_damp = ImageTexture.create_from_image(img)
	return _damp


func _process(delta: float) -> void:
	for f in _fans:
		f.rotation.y -= TURN * delta


## A picture of the light, or without one: what has its light at its corners.
func _shown(picture: String, outside := false) -> ShaderMaterial:
	var m := _film("res://shaders/film_hall.gdshader")
	m.set_shader_parameter("outside", outside)
	if picture == "":
		m.set_shader_parameter("per_vertex", true)
		m.set_shader_parameter("art", load(DIR + "art.webp"))
	else:
		m.set_shader_parameter("picture", load(DIR + picture + ".webp"))
		m.set_shader_parameter("bright", BRIGHT[picture])
	if picture == "room":
		m.set_shader_parameter("dado", 0.38)
	return m


static var _film_cube: ImageTexture3D
static var _around: Cubemap

static func _squares(file: String) -> Array[Image]:
	var strip: Image = load(DIR + file)
	var n := strip.get_width()
	var out: Array[Image] = []
	for i in strip.get_height() / n:
		out.append(strip.get_region(Rect2i(0, i * n, n, n)))
	return out


static func _lut() -> ImageTexture3D:
	if _film_cube == null:
		var slices := _squares("film.res")
		_film_cube = ImageTexture3D.new()
		_film_cube.create(slices[0].get_format(), slices[0].get_width(), slices[0].get_width(), slices.size(), false, slices)
	return _film_cube


static func _seen() -> Cubemap:
	if _around == null:
		var faces := _squares("seen.res")
		for f in faces:
			f.generate_mipmaps()
		_around = Cubemap.new()
		_around.create_from_images(faces)
	return _around


func _film(shader: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(shader)
	m.set_shader_parameter("film", _lut())
	m.set_shader_parameter("seen", _seen())
	return m


func _wet(picture: String, road: bool) -> ShaderMaterial:
	var m := _film("res://shaders/street_wet.gdshader")
	m.set_shader_parameter("light", load(DIR + picture + ".webp"))
	m.set_shader_parameter("bright", BRIGHT[picture])
	m.set_shader_parameter("road", road)
	m.set_shader_parameter("noise", _noise())
	if not road:
		m.set_shader_parameter("tile", load(DIR + "tile.webp"))
	return m
