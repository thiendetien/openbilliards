# Copyright (c) 2026 Bida Sim fork authors.
#
# stroke_pad.gd — sim-style stroking. Press in the pad and drag DOWN to draw
# the cue back, then push UP through the start point: the cue strikes with the
# speed of your hand at that moment (averaged over the last ~60 ms). Let go
# without pushing through and nothing happens. Works the same with a mouse
# and a finger. With `release_fires` (style "drag", the default on touch
# screens) it is pull back and let go: the further back, the harder.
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
# "drag" style, cue speed [m/s] at the shortest and the longest pull. Half a pull is a medium
# shot, three quarters a hard one, and only the last stretch is for the break.
const DRAG_MIN := 0.15
const DRAG_MAX := 8.0
const DRAG_CURVE := 2.0
const WINDOW_S := 0.05          # fit window before the strike [s] (VP4 "accum time",
                                # ShootersPool ~5x a 5-10 ms sample period)
# input curve, cue speed = INPUT_M * hand speed + INPUT_C (ShootersPool exposes
# the same two parameters as inputCurve_m / inputCurve_c)
const INPUT_M := 1.0
const INPUT_C := 0.0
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
var release_fires := false      # "drag" style: letting go strikes, power = pull length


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
	if release_fires:
		if _active and _pull > ADDRESS + 0.005:
			_strike(pull_speed(_pull))
			return
		_active = false
		_set_pull(0.0)
		return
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
	if release_fires:
		_set_pull(clamp(pull, 0.0, PULL_MAX))   # pushing back up just lowers the power
	elif pull <= 0.0 and _pull > 0.0:
		_strike(_forward_speed(t, pull))   # the tip reached the ball
	else:
		_set_pull(clamp(pull, 0.0, PULL_MAX))


## "drag" style power: longer pull = harder, eased so soft shots are easy.
func pull_speed(p: float) -> float:
	var f: float = clamp((p - ADDRESS) / (PULL_MAX - ADDRESS), 0.0, 1.0)
	return lerpf(DRAG_MIN, DRAG_MAX, pow(f, DRAG_CURVE)) * clampf(sensitivity / 1.4, 0.5, 1.6)


## Forward hand speed [m/s, after gain and input curve]: least-squares slope of
## cue position over time ("velocity best fit", as VP4 does) over the samples of
## the last WINDOW_S that belong to the forward run since the backswing apex (a
## pause at the apex must not dilute it). One noisy mouse report cannot swing a
## fit the way it swings a two-point difference.
func _forward_speed(_t: float, _pull: float) -> float:
	var k := _samples.size() - 1
	while k > 0 and _samples[k - 1][1] >= _samples[k][1]:
		k -= 1
	var n := _samples.size() - k
	if n < 2:
		return 0.0
	var mt := 0.0
	var mp := 0.0
	for i in range(k, _samples.size()):
		mt += _samples[i][0]
		mp += _samples[i][1]
	mt /= n
	mp /= n
	var num := 0.0
	var den := 0.0
	for i in range(k, _samples.size()):
		var dt: float = _samples[i][0] - mt
		num += dt * (_samples[i][1] - mp)
		den += dt * dt
	if den <= 1e-12:
		return 0.0
	var hand: float = max(0.0, -num / den) * SPEED_GAIN * sensitivity * fine
	return INPUT_M * hand + (INPUT_C if hand > 0.0 else 0.0)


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
	draw_style_box(UiKit.box(Color(UiKit.PANEL, 0.80), 10), Rect2(Vector2.ZERO, size))
	var x := size.x * 0.5
	var top := 58.0
	var foot := size.y - 48.0
	draw_style_box(UiKit.box(Color(UiKit.WELL, 0.8), 14, Color.TRANSPARENT, 0), Rect2(x - 20, 18, 40, foot - 12))
	for k in 5:   # marks every quarter of the backswing
		var y := top + 6.0 + k * 0.25 * (foot - top) * 0.62
		draw_line(Vector2(x - 32, y), Vector2(x - 24, y), UiKit.DIM, 2.0)
		draw_line(Vector2(x + 24, y), Vector2(x + 32, y), UiKit.DIM, 2.0)
	draw_circle(Vector2(x, top - 17), 16, UiKit.IVORY, true, -1, true)   # the cue ball, and the cue drawn back from it
	var tip := top + 5.0 + _pull / PULL_MAX * (foot - top) * 0.62
	var parts := [[0.0, 6.0, Color("4a90d0")], [6.0, 16.0, UiKit.IVORY], [16.0, 190.0, Color("dfbd8c")], [190.0, 198.0, UiKit.GOLD], [198.0, 600.0, Color("3a2016")]]
	for p in parts:
		var a := minf(tip + p[0], foot)
		var b := minf(tip + p[1], foot)
		if b > a:
			var wa := 4.5 + (a - tip) * 0.018
			var wb := 4.5 + (b - tip) * 0.018
			draw_colored_polygon(PackedVector2Array([Vector2(x - wa, a), Vector2(x + wa, a), Vector2(x + wb, b), Vector2(x - wb, b)]), p[2])
	var shown := pull_speed(_pull) if release_fires and _active else _last_speed
	var text := "%.1f m/s" % shown if shown > 0.0 else "Kéo cơ"
	draw_string(UiKit.HEAD, Vector2(0, size.y - 15), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 21, UiKit.GOLD if _active else UiKit.IVORY)


## Put the cue down without a strike, whatever the hand is doing.
func cancel() -> void:
	_active = false
	_set_pull(0.0)
