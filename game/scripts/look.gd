# Copyright (c) 2026 Bida Sim fork authors.
#
# look.gd — how the light of each hall falls on the table and on the balls, and the hall
# behind the table out of focus. On top of the light Blender worked out (table_light.gd).
class_name Look
extends RefCounted

# how much the light gathers in the middle of the table, and shows in the nap of the cloth
const POOL := {"studio": 0.55, "hanoi": 0.65, "emerald": 0.70, "red": 0.75, "club": 0.75, "street": 0.35}
const SHEEN := {"studio": 0.35, "hanoi": 0.40, "emerald": 0.40, "red": 0.40, "club": 0.45, "street": 0.25}
const UNEVEN := 0.10               # how much the nap lies this way and that
const UNDER := 0.60                # the wide dark round the foot of a ball
const BOUNCE := 1.9                # how much of its colour the cloth throws up at a ball
const WHITER := Vector3(0.99, 1.04, 1.22)      # the cue ball: new, not old ivory
const BLUR := 0.11
const BEHIND := 0.25               # the blur sets in this far behind the table [m]


## The level for graphics cards. Its shaders are only loaded where it is on.
static func ultra() -> bool:
	return GameSettings.level() == "ultra"


static func cloth(hall: String) -> void:
	var low := GameSettings.level() == "low"
	TableBuilder.set_fine(ultra())
	TableBuilder.set_look({
		"line_of": float(maxi(ClothPicker.HALLS.keys().find(hall), 0)),      # its name on the cushions
		"nap": CueStick.grain(), "pool": POOL.get(hall, 0.6),
		"sheen": 0.0 if low else SHEEN.get(hall, 0.35), "uneven": 0.0 if low else UNEVEN,
	})
	var sm := BallTextures.shadow()
	sm.shader = load("res://shaders/ball_shadow_ultra.gdshader" if ultra() else "res://shaders/ball_shadow.gdshader")
	sm.set_shader_parameter("around", UNDER)


## `id`: of the ball, `dark`: its shadow.
static func ball(m: ShaderMaterial, id: int, dark: GeometryInstance3D) -> void:
	m.shader = load("res://shaders/ball_ultra.gdshader" if ultra() else "res://shaders/ball.gdshader")
	if ultra():
		var c: Color = BallTextures.CREAM if id == 0 else BallTextures.CREAM.lerp(BallTextures.COLORS[id - 8], 0.5) if id > 8 else BallTextures.COLORS[id]
		c = c.srgb_to_linear()
		dark.set_instance_shader_parameter("hue", Vector3(c.r, c.g, c.b))
	m.set_shader_parameter("bounce", BOUNCE)
	m.set_shader_parameter("stain", WHITER if id == 0 else Vector3.ONE)


## The balls mirror the cue (Ultra only).
static func cue(balls: Array, ends: Array, front := Vector3(0.62, 0.46, 0.28)) -> void:
	for n: MeshInstance3D in balls:
		n.material_override.set_shader_parameter("cue_front", front)
		n.material_override.set_shader_parameter("cue_tip", ends[0])
		n.material_override.set_shader_parameter("cue_butt", ends[1])


## The hall out of focus, the whole table sharp wherever the camera is.
static func focus(cam: Camera3D, half: Vector2) -> void:
	if GameSettings.level() == "low" or not GameSettings.read("video/blur"):
		cam.attributes = null
		return
	var a := cam.attributes as CameraAttributesPractical
	if a == null or a.dof_blur_near_enabled:       # (the film has its own)
		a = CameraAttributesPractical.new()
		a.dof_blur_far_enabled = true
		a.dof_blur_far_transition = 1.6
		a.dof_blur_amount = BLUR
		cam.attributes = a
	a.dof_blur_amount = BLUR * (cam.get_viewport().scaling_3d_scale if ultra() else 1.0)      # (it counts in pixels)
	var far := 0.0
	for x in [-half.x, half.x]:
		for z in [-half.y, half.y]:
			far = maxf(far, (Vector3(x, 0, z) - cam.global_position).dot(-cam.global_basis.z))
	a.dof_blur_far_distance = far + BEHIND
