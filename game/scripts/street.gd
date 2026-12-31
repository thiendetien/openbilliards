# Copyright (c) 2026 Bida Sim fork authors.
#
# street.gd — a small Vietnamese pool hall at night, its shutter rolled up on a street in
# the rain. Made by tools/blender/street.py, light included; here it gets its materials, as
# in studio.gd, and what moves: the rain, the drops on the road, two ceiling fans.
class_name Street
extends Hall

const EXPOSURE := 1.0
const HIDE_LAMP := 1.76                    # the mouths of the shades above the floor: from higher up they hide the table
const HIDE_FANS := 2.6
const BACKDROP := Color(0.0060, 0.0085, 0.0170)
const HAZE := Vector3(0.0035, 0.0036, 0.0040)
const DIR := "res://assets/street/"
const LIFT := {"floor": 3.4, "room": 7.0, "road": 9.0, "fronts": 1.6}      # studio_pack.py
const RAIN := [5.6, 6.7, 8.6, 11.0]        # sheets of it, this far along the street side [m]
const TURN := 1.9                          # of the fans [rad/s]

var _fans: Array[Node3D] = []


func _ready() -> void:   # origin: the floor under the middle of the table
	var set_scene: Node3D = (load(DIR + "street.glb") as PackedScene).instantiate()
	var things := _shown("art", true, EXPOSURE * 1.9)
	var signs := _shown("art", true, EXPOSURE * 0.62)
	var outside := _shown("art", true, EXPOSURE * 1.2)
	var lamp := _shown("art", true, EXPOSURE * 2.4)
	wear(set_scene, {
		"floor": _wet("floor", false), "road": _wet("road", true),
		"room": _shown("room", false, EXPOSURE * 1.5 / LIFT["room"]), "fronts": _shown("fronts", false, EXPOSURE * 0.80 / LIFT["fronts"]),
		"furniture": things, "rods": things, "fan0": things, "fan1": things, "wires": outside, "signs": signs, "rig": lamp,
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


func _shown(picture: String, per_vertex: bool, gain: float) -> ShaderMaterial:
	var m := Studio.shown(DIR + picture + ".webp", per_vertex, gain)
	m.set_shader_parameter("haze", HAZE)
	return m


func _wet(picture: String, road: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/street_wet.gdshader")
	m.set_shader_parameter("light", load(DIR + picture + ".webp"))
	m.set_shader_parameter("road", road)
	m.set_shader_parameter("noise", _noise())
	m.set_shader_parameter("gain", EXPOSURE * (1.9 if road else 1.75) / LIFT[picture])
	if not road:
		m.set_shader_parameter("tile", load(DIR + "tile.webp"))
	if ResourceLoader.exists("res://assets/halls/around_street.webp"):      # (not while that picture is taken)
		m.set_shader_parameter("hall", BallTextures.hall("street"))
	return m
