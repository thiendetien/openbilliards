# Copyright (c) 2026 Bida Sim fork authors.
#
# backdrop.gd — the hall behind the table, out of focus, as a picture of its own. Blurring the whole
# screen only to keep the table sharp cost a third of all the drawing. What is blurred needs no fine
# pixels: the hall alone is drawn on fewer, blurred there, and put behind the table.
# Look.focus asks for it picture by picture; while nobody does, the hall is drawn as everything else is.
class_name Backdrop
extends SubViewport

const HALL_LAYER := 1 << 1
const SHEET_LAYER := 1 << 2

static var _here: Backdrop         # of the game; the tools draw without one

var _eye := Camera3D.new()
var _sheet := MeshInstance3D.new()
var _cam: Camera3D                 # asked for it in this picture
var _hall: Node3D                  # the one that is in HALL_LAYER
var _share := 0.5                  # of the width and the height of the screen


func _init() -> void:
	process_priority = 1000        # after the camera has found its place
	render_target_update_mode = UPDATE_DISABLED
	_eye.cull_mask = HALL_LAYER
	var a := CameraAttributesPractical.new()
	a.dof_blur_far_enabled = true
	_eye.attributes = a
	add_child(_eye)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_sheet.mesh = quad
	_sheet.layers = SHEET_LAYER
	_sheet.custom_aabb = AABB(Vector3.ONE * -1000.0, Vector3.ONE * 2000.0)
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sheet.visible = false
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/backdrop.gdshader")
	m.set_shader_parameter("picture", get_texture())
	m.render_priority = 10         # last: only where nothing else is
	_sheet.material_override = m


func _enter_tree() -> void:
	_here = self
	get_parent().add_child.call_deferred(_sheet)


func _exit_tree() -> void:
	if _here == self:
		_here = null


## The hall `cam` sees is to be blurred from `far` on, over `over` metres. False: there is none here.
static func ask(cam: Camera3D, far: float, over: float, much: float) -> bool:
	if _here == null or not is_instance_valid(_here._hall) or cam.get_viewport() != _here.get_parent().get_viewport():
		return false
	_here._cam = cam
	_here._share = 0.75 if Look.bright() and not GameSettings.mobile() else 0.5
	var a: CameraAttributesPractical = _here._eye.attributes
	a.dof_blur_far_distance = far
	a.dof_blur_far_transition = over
	a.dof_blur_amount = much * _here._share      # (it counts in pixels)
	return true


## The hall that stands there now, and its air: without the glow, that comes once, over the whole picture.
static func take(hall: Node3D, env: Environment) -> void:
	if _here == null:
		return
	_here._hall = hall
	_here._eye.environment = env.duplicate()
	_here._eye.environment.glow_enabled = false
	for n: VisualInstance3D in hall.find_children("*", "VisualInstance3D", true, false):
		n.layers = HALL_LAYER


func _process(_delta: float) -> void:
	var on := _cam != null and is_instance_valid(_hall) and not get_parent().get_viewport().disable_3d
	_sheet.visible = on
	render_target_update_mode = UPDATE_ALWAYS if on else UPDATE_DISABLED
	var cam := get_parent().get_viewport().get_camera_3d()
	if cam:
		cam.set_cull_mask_value(2, not on)
	if not on:
		return
	var view := _cam.get_viewport()
	var large := Vector2i(Vector2(view.size) * _share)
	if size != large:
		size = large
	msaa_3d = view.msaa_3d
	anisotropic_filtering_level = Viewport.ANISOTROPY_4X
	use_debanding = true
	_eye.global_transform = _cam.global_transform
	_eye.fov = _cam.fov
	_eye.near = _cam.near
	_eye.far = _cam.far
	_eye.h_offset = _cam.h_offset
	_eye.v_offset = _cam.v_offset
	_cam = null
