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
const BACKDROP := 1.4              # × that looks the same on the coarser picture of backdrop.gd
const BEHIND := 0.25               # the blur sets in this far behind the table [m]
const FADES := 1.6                 # and is whole after that much more

# In which order the opaque pieces are drawn: what lies in front first, so that nothing is worked out
# only to be covered. (The engine sorts by material: the wood under the cloth came before the cloth,
# and took as long as all that is seen.) The hall has 0.
const FIRST := {"ball": -6, "cue": -5, "cloth": -4, "table": -3}


## The level for graphics cards. Its shaders are only loaded where it is on.
static func ultra() -> bool:
	return GameSettings.level() == "ultra"


## Its shaders with every sample. A tablet on Ultra gets those with fewer (QUICK) like High on a PC: close to
## the balls their shadows alone took a third of the picture, and side by side it hardly shows.
static func full() -> bool:
	return ultra() and not GameSettings.mobile()


## Wood, leather and cloth as on the Ultra level: cheap enough for High everywhere.
static func rich() -> bool:
	return GameSettings.level() in ["high", "ultra"]


## The balls and the cue lit and mirrored as on the Ultra level, and its finer light: not for a phone on High.
static func bright() -> bool:
	return ultra() or rich() and not GameSettings.mobile()


## The shader of that name for this level.
static func shader(id: String, like_ultra: bool) -> Shader:
	return load("res://shaders/%s%s.gdshader" % [id, "" if not like_ultra else "_ultra" if full() else "_high"])


static func cloth(hall: String) -> void:
	var low := GameSettings.level() == "low"
	TableBuilder.set_fine(rich(), bright())
	TableBuilder.set_look({
		"line_of": float(maxi(ClothPicker.HALLS.keys().find(hall), 0)),      # its name on the cushions
		"nap": CueStick.grain(), "pool": POOL.get(hall, 0.6),
		"sheen": 0.0 if low else SHEEN.get(hall, 0.35), "uneven": 0.0 if low else UNEVEN,
	})
	var sm := BallTextures.shadow()
	sm.shader = shader("ball_shadow", bright())
	sm.set_shader_parameter("around", UNDER)


## `id`: of the ball, `dark`: its shadow.
static func ball(m: ShaderMaterial, id: int, dark: GeometryInstance3D) -> void:
	m.shader = shader("ball", bright())
	if bright():
		var c: Color = BallTextures.CREAM if id == 0 else BallTextures.CREAM.lerp(BallTextures.COLORS[id - 8], 0.5) if id > 8 else BallTextures.COLORS[id]
		c = c.srgb_to_linear()
		dark.set_instance_shader_parameter("hue", Vector3(c.r, c.g, c.b))
	m.set_shader_parameter("bounce", BOUNCE)
	m.set_shader_parameter("stain", WHITER if id == 0 else Vector3.ONE)


## The balls mirror the cue (where bright()).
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
	var far := 0.0
	for x in [-half.x, half.x]:
		for z in [-half.y, half.y]:
			far = maxf(far, (Vector3(x, 0, z) - cam.global_position).dot(-cam.global_basis.z))
	if Backdrop.ask(cam, far + BEHIND, FADES, BLUR * BACKDROP):
		cam.attributes = null
		return
	var a := cam.attributes as CameraAttributesPractical
	if a == null or a.dof_blur_near_enabled:       # (the film has its own)
		a = CameraAttributesPractical.new()
		a.dof_blur_far_enabled = true
		a.dof_blur_far_transition = FADES
		a.dof_blur_amount = BLUR
		cam.attributes = a
	a.dof_blur_amount = BLUR * (cam.get_viewport().scaling_3d_scale if ultra() else 1.0)      # (it counts in pixels)
	a.dof_blur_far_distance = far + BEHIND
