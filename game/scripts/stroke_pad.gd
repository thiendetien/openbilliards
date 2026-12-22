# Copyright (c) 2026 Bida Sim fork authors.
#
# stroke_pad.gd — sim-style stroking. Press in the pad and drag DOWN to draw
# the cue back, then push UP through the start point: the cue strikes with the
# speed of your hand at that moment (averaged over the last ~60 ms). Let go
# without pushing through and nothing happens. Works the same with a mouse
# and a finger.
#
# Signals carry metres and m/s; main.gd poses the cue and fires the shot.
class_name StrokePad
extends Control

signal pull_changed(pull_m: float)
signal struck(speed_ms: float)

const PX_TO_M := 0.0009         # pad/mouse pixels → cue travel [m]
const SPEED_GAIN := 1.0         # cue speed = hand speed × gain (settings later)
const PULL_MAX := 0.30          # longest backswing [m]
const V_MIN := 0.1            # softest stroke [m/s] (a gentle touch shot)
const V_MAX := 10.0
const WINDOW_S := 0.06
const ADDRESS := 0.015          # the cue starts this far behind the ball [m]: a
                                # forward push alone strikes, no backswing needed
const RELEASE_MIN_V := 0.12     # letting go while pushing faster than this strikes
const RELEASE_STALE_S := 0.08   # ...if the hand moved within this long

var sensitivity := 1.4          # player setting ([ and ] on PC)
var fine := 1.0                 # 0.5 while Shift is held (soft, precise shots)
var _active := false
var _start_y := 0.0
var _pull := 0.0
var _samples: Array = []        # [time_s, pull_m]
var _last_speed := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(120, 300)


func _now() -> float:
	return Time.get_ticks_usec() / 1e6


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			begin_stroke(ev.position.y)
		else:
			end_stroke()
		accept_event()
	elif ev is InputEventMouseMotion and _active:
		move_stroke(ev.position.y)
		accept_event()


## The stroke API (also driven by main.gd: S / left button + mouse on PC).
## The cue starts at the address position ADDRESS behind the ball.
func begin_stroke(y: float) -> void:
	_active = true
	_start_y = y - ADDRESS / PX_TO_M
	_samples = [[_now(), ADDRESS]]
	_set_pull(ADDRESS)


## Letting go: if the hand is still pushing forward, that is the stroke (fire
## at the current hand speed); if it had stopped, the stroke is cancelled.
func end_stroke() -> void:
	if _active and _samples.size() >= 2:
		var last: Array = _samples[_samples.size() - 1]
		var v := _forward_speed(last[0], last[1])
		if v >= RELEASE_MIN_V and _now() - last[0] <= RELEASE_STALE_S:
			_strike(v)
			return
	_active = false
	_set_pull(0.0)


func move_stroke(y: float) -> void:
	if not _active:
		return
	var pull := (y - _start_y) * PX_TO_M
	var t := _now()
	_samples.append([t, pull])
	while _samples.size() > 2 and t - _samples[0][0] > WINDOW_S:
		_samples.pop_front()
	if pull <= 0.0 and _pull > 0.0:
		_strike(_forward_speed(t, pull))   # the tip reached the ball
	else:
		_set_pull(clamp(pull, 0.0, PULL_MAX))


## Hand speed over the forward-moving tail of the window (a pause at the end
## of the backswing must not dilute it) [m/s, after gain].
func _forward_speed(t: float, pull: float) -> float:
	var k := _samples.size() - 1
	while k > 0 and _samples[k - 1][1] >= _samples[k][1]:
		k -= 1
	var s0: Array = _samples[k]
	var dt: float = max(t - s0[0], 1e-3)
	return max(0.0, (s0[1] - pull) / dt * SPEED_GAIN * sensitivity * fine)


func _strike(v: float) -> void:
	_active = false
	_set_pull(0.0)
	_last_speed = clamp(v, V_MIN, V_MAX)
	struck.emit(_last_speed)


## Current forward hand speed [m/s] (0 when not pushing) — the HUD shows it
## live so the player learns what a stroke is worth.
func live_speed() -> float:
	if not _active or _samples.size() < 2:
		return 0.0
	var b: Array = _samples[_samples.size() - 1]
	if _now() - b[0] > RELEASE_STALE_S:
		return 0.0
	return _forward_speed(b[0], b[1])


func is_active() -> bool:
	return _active


func _set_pull(p: float) -> void:
	_pull = p
	pull_changed.emit(p)
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0, 0, 0, 0.35))
	draw_rect(r, Color(1, 1, 1, 0.25), false, 2.0)
	var top := 24.0
	draw_line(Vector2(8, top), Vector2(size.x - 8, top), Color(1, 1, 1, 0.5), 2.0)
	var fill := _pull / PULL_MAX * (size.y - top - 8)
	draw_rect(Rect2(Vector2(size.x * 0.5 - 6, top), Vector2(12, fill)), Color(0.95, 0.75, 0.2, 0.85))
	var f := get_theme_default_font()
	draw_string(f, Vector2(0, 16), "KÉO CƠ", HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, Color(1, 1, 1, 0.8))
	if _last_speed > 0.0:
		draw_string(f, Vector2(0, size.y - 10), "%.1f m/s" % _last_speed, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, Color(1, 1, 1, 0.8))
