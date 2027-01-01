# Copyright (c) 2026 Bida Sim fork authors.
#
# backdrop.gd — the hall behind the table, out of focus, as a picture of its own. Blurring the whole
# screen only to keep the table sharp cost a third of all the drawing. What is blurred needs no fine
# pixels: the hall alone is drawn on fewer, made smaller and softer twice (soften.gdshader), and put
# behind the table (backdrop.gdshader), the softer the farther off.
# Look.focus asks for it picture by picture; while nobody does, the hall is drawn as everything else is.
class_name Backdrop
extends Node

const HALL_LAYER := 1 << 1
const SHEET_LAYER := 1 << 2
const LINES := [380, 190]          # of the two softer pictures: this is how blurred they are, on any screen

static var _here: Backdrop         # of the game; the tools draw without one

var _view := SubViewport.new()     # the hall as it is
var _soft: Array[SubViewport] = []
var _eye := Camera3D.new()
var _sheet := MeshInstance3D.new()
var _cam: Camera3D                 # asked for it in this picture
var _hall: Node3D                  # the one that is in HALL_LAYER
var _share := 0.5                  # of the width and the height of the screen


func _init() -> void:
	process_priority = 1000        # after the camera has found its place
	_eye.cull_mask = HALL_LAYER
	_view.add_child(_eye)
	_view.use_debanding = true
	_view.anisotropic_filtering_level = Viewport.ANISOTROPY_4X
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/backdrop.gdshader")
	m.render_priority = 10         # last: only where nothing else is
	m.set_shader_parameter("picture", _view.get_texture())
	var inner := _view             # each inside the next: the engine draws the inner ones first
	for i in LINES.size():
		var v := SubViewport.new()
		v.disable_3d = true
		v.use_hdr_2d = true        # plain light, in steps too fine to show as bands in a dark hall
		var r := ColorRect.new()
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		r.material = ShaderMaterial.new()
		r.material.shader = preload("res://shaders/soften.gdshader")
		r.material.set_shader_parameter("plain", i > 0)
		r.material.set_shader_parameter("light" if i > 0 else "shown", inner.get_texture())
		v.add_child(r)
		v.add_child(inner)
		_soft.append(v)
		m.set_shader_parameter(["soft", "softer"][i], v.get_texture())
		inner = v
	add_child(inner)
	for v: SubViewport in [_view] + _soft:
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_sheet.mesh = quad
	_sheet.layers = SHEET_LAYER
	_sheet.custom_aabb = AABB(Vector3.ONE * -1000.0, Vector3.ONE * 2000.0)
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sheet.visible = false
	_sheet.material_override = m
	add_child(_sheet)


func _enter_tree() -> void:
	_here = self


func _exit_tree() -> void:
	if _here == self:
		_here = null


## The hall `cam` sees is to be blurred from `far` on, over `over` metres. False: there is none here.
static func ask(cam: Camera3D, far: float, over: float) -> bool:
	if _here == null or not is_instance_valid(_here._hall) or cam.get_viewport() != _here.get_viewport():
		return false
	_here._cam = cam
	_here._share = 0.75 if Look.bright() and not GameSettings.mobile() else 0.5
	var m: ShaderMaterial = _here._sheet.material_override
	m.set_shader_parameter("far", far)
	m.set_shader_parameter("over", over)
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
	var on := _cam != null and is_instance_valid(_hall) and not get_viewport().disable_3d
	_sheet.visible = on
	for v: SubViewport in [_view] + _soft:
		v.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	var cam := get_viewport().get_camera_3d()
	if cam:
		cam.set_cull_mask_value(2, not on)
	if not on:
		return
	var screen := Vector2(_cam.get_viewport().size)
	_resize(_view, screen * _share)
	for i in LINES.size():
		_resize(_soft[i], screen * (LINES[i] / screen.y))
	_view.msaa_3d = _cam.get_viewport().msaa_3d
	_eye.global_transform = _cam.global_transform
	_eye.fov = _cam.fov
	_eye.near = _cam.near
	_eye.far = _cam.far
	_eye.h_offset = _cam.h_offset
	_eye.v_offset = _cam.v_offset
	_cam = null


func _resize(v: SubViewport, to: Vector2) -> void:
	if v.size != Vector2i(to.round()):
		v.size = Vector2i(to.round())
