# Copyright (c) 2026 Bida Sim fork authors.
#
# replay.gd — watch the last shot again: four cameras, slow motion, a time bar.
# The kernel's record of that shot is played back, nothing is simulated twice.
class_name Replay
extends CanvasLayer

const LEAD := 0.7           # the cue draws back and comes through before t = 0 [s]
const DRAW := 0.16          # how far it draws back [m]
const TAIL := 0.6
const SPEEDS := [[1.0, "1×"], [0.5, "½×"], [0.25, "¼×"]]
const VIEWS := [["table", "Toàn bàn"], ["cue", "Sau cơ"], ["ball", "Theo bi cái"], ["pocket", "Cận lỗ"]]

var main: Node3D
var _t := 0.0
var _speed := 1.0
var _view := "table"
var _paused := false
var _then := Callable()
var _was_state := 0
var _was_guide := false
var _was_base: Array[Quaternion] = []
var _last := PackedFloat64Array()
var _way := Vector2.UP          # where the cue ball is heading, smoothed
var _pocket := Vector2.INF      # where the first ball falls
var _bar: HSlider
var _pause_btn: Button
var _view_btns := {}


func _init(p_main: Node3D) -> void:
	main = p_main
	layer = 6
	visible = false


func _ready() -> void:
	var panel := PanelContainer.new()
	panel.theme = UiKit.theme()
	panel.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 14, Color(1, 1, 1, 0.08), 18))
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_bottom = -14
	add_child(panel)
	var v := UiKit.vbox(4)
	panel.add_child(v)
	_bar = HSlider.new()
	_bar.min_value = -LEAD
	_bar.step = 0.01
	_bar.custom_minimum_size.y = 34
	_bar.focus_mode = Control.FOCUS_NONE
	_bar.value_changed.connect(seek)
	v.add_child(_bar)
	var row := UiKit.hbox(8)
	v.add_child(row)
	_pause_btn = UiKit.button("Dừng", toggle_pause, 96, 50)
	row.add_child(_pause_btn)
	_gap(row)
	_radio(row, SPEEDS, func(s): _speed = s, 58)
	_gap(row)
	_view_btns = _radio(row, VIEWS, func(w): _view = w, 104)
	_gap(row)
	row.add_child(UiKit.button("Đóng", close, 90, 50))


func _gap(row: Container) -> void:
	var c := Control.new()
	c.custom_minimum_size.x = 14
	row.add_child(c)


func _radio(row: Container, options: Array, pick: Callable, w: int) -> Dictionary:
	var group := ButtonGroup.new()
	var out := {}
	for o in options:
		var b := UiKit.button(o[1], pick.bind(o[0]), w, 50)
		b.toggle_mode = true
		b.button_group = group
		b.add_theme_font_size_override("font_size", 18)
		b.set_pressed_no_signal(out.is_empty())
		row.add_child(b)
		out[o[0]] = b
	return out


## `then` runs after closing (the rack-over dialog comes back).
func open(then := Callable()) -> void:
	if visible or not main.can_replay() or not main.sim.replay_begin():
		return
	_then = then
	_was_state = main.state
	_was_guide = main.aim_guide.visible
	_was_base = main.ball_base.duplicate()
	main.state = main.State.REPLAY
	main.aim_guide.visible = false
	main.hud_layer.visible = false
	main.ui.visible = false
	main.ball_base.assign(main.shot_base)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	visible = true
	_bar.max_value = main.sim.duration() + TAIL
	_pocket = Vector2.INF
	var cues: PackedFloat64Array = main.sim.sound_cues()
	for i in range(0, cues.size(), 5):
		if int(cues[i + 1]) == SoundBank.POCKET:
			_pocket = Vector2(cues[i + 3], cues[i + 4])
			break
	_view_btns["pocket"].disabled = _pocket == Vector2.INF
	if _view == "pocket" and _pocket == Vector2.INF:
		_pick_view("table")
	main.sound.begin(cues)
	restart()


func close() -> void:
	if not visible:
		return
	visible = false
	main.sound.stop()
	main.sim.replay_end()
	main.ball_base.assign(_was_base)
	main.state = _was_state
	main.aim_guide.visible = _was_guide
	main.hud_layer.visible = true
	main.ui.visible = true
	main._apply_samples(main.sim.rest_samples())
	if _then.is_valid():
		_then.call()
	elif main.state == main.State.AIM:
		main._capture_mouse()


func restart() -> void:
	_way = Vector2.from_angle(main._shot_phi)
	seek(-LEAD)
	_set_paused(false)


func toggle_pause() -> void:
	if _t >= _bar.max_value:
		restart()
	else:
		_set_paused(not _paused)


func _set_paused(on: bool) -> void:
	_paused = on
	_pause_btn.text = ("Xem lại" if _t >= _bar.max_value else "Chạy") if on else "Dừng"


func _pick_view(view: String) -> void:
	if not _view_btns[view].disabled:
		_view = view
		_view_btns[view].button_pressed = true


func seek(to: float) -> void:
	_t = to
	main.sound.seek(to)
	_last = main.sim.sample(maxf(to, 0.0))
	_show()


## One frame of playback, called by main.
func advance(delta: float) -> void:
	if _paused or main.menu.is_open():
		main.sound.advance(_t, 0.0)
		return
	var step := delta * _speed
	_t += step
	_show()
	var s: PackedFloat64Array = main.sim.sample(clampf(_t, 0.0, main.sim.duration()))
	main.sound.advance(_t, main._rolling_speed(s, step))
	var go := Vector2(s[0] - _last[0], s[1] - _last[1])
	if go.length() > 0.05 * step:
		_way = _way.lerp(go.normalized(), 1.0 - exp(-2.5 * step)).normalized()
	_last = s
	main._last_samples = s
	if _t >= _bar.max_value:
		_t = _bar.max_value
		_set_paused(true)


func _show() -> void:
	_bar.set_value_no_signal(_t)
	main._apply_samples(main.sim.sample(clampf(_t, 0.0, main.sim.duration())))


## Cue travel along its axis now: + drawn back, - followed through. INF: put away.
func cue_pull() -> float:
	if _t > 0.5:
		return INF
	if _t >= 0.0:
		return -minf(_t * 0.3, 0.02)
	var u := 1.0 + _t / LEAD          # 0 → 1 up to the strike
	return DRAW * (smoothstep(0.0, 0.65, u) if u < 0.65 else 1.0 - pow((u - 0.65) / 0.35, 2.0))


## [eye, look at] in the kernel frame, or [] for the view of the whole table.
func camera() -> Array:
	var r: float = main.ball_r
	match _view:
		"cue":
			var d := Vector3(cos(main._shot_phi), sin(main._shot_phi), 0.0)
			var c: Vector3 = main._shot_center
			return [c - d * 1.15 + Vector3(0, 0, 0.5), c + d * 0.5]
		"ball":
			var c := Vector3(_last[0], _last[1], r)
			var d := Vector3(_way.x, _way.y, 0.0)
			return [c - d * 0.75 + Vector3(0, 0, 0.32), c + d * 0.25]
		"pocket":
			var out := _pocket.sign().normalized() if absf(_pocket.y) > 0.3 else Vector2(signf(_pocket.x), 0.0)
			var eye := _pocket + out * 0.5
			var at := _pocket - out * 0.04   # above the middle: the bar covers the bottom
			return [Vector3(eye.x, eye.y, 0.55), Vector3(at.x, at.y, 0.0)]
	return []


func key(ev: InputEventKey) -> void:
	if not ev.pressed:
		return
	match ev.keycode:
		KEY_ESCAPE, KEY_X:
			close()
		KEY_SPACE:
			toggle_pause()
		KEY_LEFT:
			seek(maxf(_t - 0.25, -LEAD))
		KEY_RIGHT:
			seek(minf(_t + 0.25, _bar.max_value))
		KEY_1, KEY_2, KEY_3, KEY_4:
			_pick_view(VIEWS[ev.keycode - KEY_1][0])
