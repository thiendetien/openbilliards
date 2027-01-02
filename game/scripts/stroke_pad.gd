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
signal taken                   # a hand has taken the cue

const PX_TO_M := 0.0009         # pad/mouse pixels → cue travel [m]
const SPEED_GAIN := 1.0         # cue speed = hand speed × gain (settings later)
const PULL_MAX := 0.30          # longest backswing [m]
const V_MIN := 0.1            # softest stroke [m/s] (a gentle touch shot)
const V_MAX := 10.0
const KNEE := 3.5               # up to here a stroke is worth what it always was [m/s]
# "drag" style, cue speed [m/s] at the shortest and the longest pull. Set by the
# player's hand: at half a pull 2.0 felt far too strong and 3.0 a little weak; this gives at
# half what 3.0 gave at 60 %.
const DRAG_MIN := 0.15
const DRAG_MAX := 8.0
const DRAG_CURVE := 2.2
const DRAG_CURVE_PAD := 1.7     # on a tablet: since the playing cue stops at 6 m/s, 2.2 was too soft there
# ...where the groove is 6 cm long or more, drawn back all the way. A shorter groove (a
# phone: ~3.5 cm) eases harder, so that a short pull is still a soft shot there.
const DRAG_TRACK_CM := 6.0
const DRAG_CURVE_MAX := 2.0     # × DRAG_CURVE at most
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
const LEAST := 0.005            # "drag" style: a shorter pull is no shot [m]

const GROOVE := 58.0            # how wide the groove is drawn [px]
const SLACK := 8.0              # a finger this far beside the groove still takes the cue [px]
# from .. to behind the tip [px]: chalked leather, ferrule, maple, ring, forearm, ring, wrap
const CUE := [[0.0, 6.0, Color("3f86c6")], [6.0, 20.0, Color("ece6d6")], [20.0, 250.0, Color("d9b27c")],
	[250.0, 254.0, Color("c9a227")], [254.0, 262.0, Color("15100d")], [262.0, 266.0, Color("c9a227")],
	[266.0, 390.0, Color("4a2317")], [390.0, 394.0, Color("c9a227")], [394.0, 1200.0, Color("1d1a1a")]]

var sensitivity := 1.4          # player setting ([ and ] on PC)
var hardest := V_MAX           # what the cue in hand gives at full power [m/s]
var fine := 1.0                 # 0.5 while Shift is held (soft, precise shots)
var _active := false
var _finger := -1               # touch: which one has the cue
var ready_for := true:          # false: not the player's shot now
	set(v):
		if v != ready_for:
			ready_for = v
			queue_redraw()
var _start_y := 0.0
var _pull := 0.0
var _samples: Array = []        # [time_s, pull_m]
var _last_speed := 0.0
var release_fires := false      # "drag" style: letting go strikes, power = pull length


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(120, 300)


## Only the groove takes the cue. The marks and the number beside it are there to look at: a
## finger on them aims, as anywhere on the table.
func _has_point(at: Vector2) -> bool:
	return Rect2(size.x - GROOVE - 2.0 - SLACK, 0.0, GROOVE + 2.0 + SLACK, size.y).has_point(at)


func _now() -> float:
	return Time.get_ticks_usec() / 1e6


## On a touch screen any finger will do, also with another one resting on the table: the
## mouse the system makes of a finger is only ever the first.
func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		if ev.pressed and _finger < 0 and ready_for:
			_finger = ev.index
			begin_stroke(ev.position.y)
		accept_event()
	elif UiKit.touch:
		return
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed and ready_for:
			begin_stroke(ev.position.y)
		else:
			end_stroke()
		accept_event()
	elif ev is InputEventMouseMotion and _active:
		move_stroke(ev.position.y)
		accept_event()


## The finger that took the cue keeps it wherever it goes.
func _input(ev: InputEvent) -> void:
	if _finger < 0:
		return
	if ev is InputEventScreenDrag and ev.index == _finger:
		move_stroke((get_global_transform_with_canvas().affine_inverse() * ev.position).y)
	elif ev is InputEventScreenTouch and ev.index == _finger and not ev.pressed:
		_finger = -1
		if ev.canceled:   # taken by the system (a call, a swipe from the edge)
			cancel()
		else:
			end_stroke()


## The stroke API (also driven by main.gd: S / left button + mouse on PC).
## The cue starts at the address position ADDRESS behind the ball.
func begin_stroke(y: float) -> void:
	taken.emit()
	_active = true
	_start_y = y - ADDRESS / _px_to_m()
	_samples = [[_now(), ADDRESS]]
	_set_pull(ADDRESS)


## Letting go: if the hand is still pushing forward, that is the stroke (fire
## at the current hand speed); if it had stopped, the stroke is cancelled.
func end_stroke() -> void:
	if release_fires:
		if _active and _pull > ADDRESS + LEAST:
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
	var pull := (y - _start_y) * _px_to_m()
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


## Pushing, the hand's own speed counts, so a pixel is always the same length. Pulling and
## letting go, all of the track is all of the backswing.
func _px_to_m() -> float:
	return (PULL_MAX - ADDRESS) / _track() if release_fires else PX_TO_M


## "drag" style power: longer pull = harder, eased so soft shots are easy.
func pull_speed(p: float) -> float:
	var f: float = clamp((p - ADDRESS) / (PULL_MAX - ADDRESS), 0.0, 1.0)
	return _held(lerpf(DRAG_MIN, DRAG_MAX, pow(f, _drag_curve())) * clampf(sensitivity / 1.4, 0.5, 1.6), DRAG_MAX)


## The ease of the pull for this groove: the iPad's own, or harder where the groove is shorter
## under the finger.
func _drag_curve() -> float:
	var curve := DRAG_CURVE_PAD if UiKit.touch and not UiKit.phone() else DRAG_CURVE
	var dpi := DisplayServer.screen_get_dpi()
	if dpi <= 0 or not is_inside_tree():
		return curve
	var cm := _track() * get_screen_transform().get_scale().y / dpi * 2.54
	return curve * clampf(DRAG_TRACK_CM / maxf(cm, 0.1), 1.0, DRAG_CURVE_MAX)


## Above the knee the strokes up to `top` share what is left to the hardest one, so that the
## end of the way is not all the same shot.
func _held(v: float, top: float) -> float:
	if hardest >= top or v <= KNEE:
		return v
	return lerpf(KNEE, hardest, minf((v - KNEE) / (top - KNEE), 1.0))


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
	return _held(INPUT_M * hand + (INPUT_C if hand > 0.0 else 0.0), V_MAX)


func _strike(v: float) -> void:
	_active = false
	_last_speed = clamp(v, V_MIN, V_MAX)
	struck.emit(_last_speed)   # first: the cue swings from where it was drawn back to
	_set_pull(0.0)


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


## How long the way of the tip is, drawn back all the way [px]: the drawn cue goes with
## the finger.
func _track() -> float:
	return maxf(size.y * 0.62, 200.0)


## How hard this pull strikes, 0..1 of the way.
func _share() -> float:
	return clampf((_pull - ADDRESS) / (PULL_MAX - ADDRESS), 0.0, 1.0)


## A groove with the cue in it and the ball at its end. Drawing back leaves the groove lit
## behind the tip; how much that is stands beside it. The rest of the pad does not take touches (_has_point).
func _draw() -> void:
	var x := size.x - GROOVE * 0.5 - 2.0
	var top := GROOVE + 4.0                  # where the tip rests
	var foot := size.y - 9.0
	var track := minf(_track(), foot - top - 40.0)
	var share := _share() if _active else 0.0
	var tip := top + share * track
	var see := 1.0 if ready_for else 0.35

	var groove := UiKit.box(Color(UiKit.WELL, 0.74 * see), int(GROOVE * 0.5), Color(UiKit.IVORY, 0.16 * see))
	groove.anti_aliasing_size = 1.2
	draw_style_box(groove, Rect2(x - GROOVE * 0.5, 0, GROOVE, size.y))
	if share > 0.0:
		var from := top - 2.0
		for w in [[15.0, 0.16], [6.0, 1.0]]:   # a soft streak and its bright middle
			for i in 16:
				var u0 := i / 16.0
				var u1 := (i + 1) / 16.0
				var c0 := Color(_heat(share * u0), w[1] * lerpf(0.25, 1.0, u0))
				var c1 := Color(_heat(share * u1), w[1] * lerpf(0.25, 1.0, u1))
				var y0 := lerpf(from, tip, u0)
				var y1 := lerpf(from, tip, u1)
				draw_polygon(PackedVector2Array([Vector2(x - w[0], y0), Vector2(x + w[0], y0), Vector2(x + w[0], y1), Vector2(x - w[0], y1)]),
					PackedColorArray([c0, c0, c1, c1]))
	for k in range(1, 5):   # every quarter, the half a little longer
		var y := top + k * 0.25 * track
		var on := share >= k * 0.25 - 0.005
		var long := 12.0 if k % 2 == 0 else 7.0
		var edge := x - GROOVE * 0.5 - 6.0
		draw_line(Vector2(edge - long, y), Vector2(edge, y), Color(_heat(k * 0.25) if on else UiKit.IVORY, (1.0 if on else 0.45) * see), 2.5, true)

	# the ball: lit from above like those on the table
	var ball := Vector2(x, GROOVE * 0.5)
	for k in 8:
		var u := k / 7.0
		draw_circle(ball + Vector2(-2.5, -4.0) * u, lerpf(22.0, 5.0, u), Color(Color("a9a391").lerp(Color("fffdf4"), sqrt(u)), see), true, -1, true)

	for p in CUE:
		var from := minf(tip + p[0], foot)
		var to := minf(tip + p[1], foot)
		if to > from:
			_wood(x, from, to, _half(from - tip), _half(to - tip), Color(p[2], see))
	if not _active or not ready_for:
		return
	var text := "%.1f" % live_speed()
	if release_fires:
		text = "%.0f%%" % (share * 100.0) if _pull > ADDRESS + LEAST else Lang.t("Bỏ")
	var at := Rect2(x - GROOVE * 0.5 - 24.0 - 76.0, clampf(tip - 21.0, 0.0, size.y - 42.0), 76, 42)
	draw_style_box(UiKit.box(Color(UiKit.PANEL, 0.92), 21), at)
	draw_string(UiKit.HEAD, at.position + Vector2(0, 30), text, HORIZONTAL_ALIGNMENT_CENTER, at.size.x, 26, _heat(share) if share > 0.0 else UiKit.IVORY)


## Half as wide as the cue is this far behind its tip.
static func _half(behind: float) -> float:
	return 5.0 + behind * 0.0125


## A piece of the round cue: bright along the middle, dark towards its edges.
func _wood(x: float, y0: float, y1: float, w0: float, w1: float, color: Color) -> void:
	var across := [-1.0, -0.35, 0.1, 1.0]
	var shade := [color.darkened(0.45), color.lightened(0.22), color, color.darkened(0.55)]
	for i in 3:
		draw_polygon(
			PackedVector2Array([Vector2(x + across[i] * w0, y0), Vector2(x + across[i + 1] * w0, y0),
				Vector2(x + across[i + 1] * w1, y1), Vector2(x + across[i] * w1, y1)]),
			PackedColorArray([shade[i], shade[i + 1], shade[i + 1], shade[i]]))
	draw_line(Vector2(x - w0, y0), Vector2(x - w1, y1), shade[0], 1.2, true)
	draw_line(Vector2(x + w0, y0), Vector2(x + w1, y1), shade[3], 1.2, true)


## Ivory for a touch, gold for a hard shot, red for the break.
static func _heat(share: float) -> Color:
	return UiKit.IVORY.lerp(UiKit.GOLD, clampf(share * 1.8, 0.0, 1.0)).lerp(UiKit.RED, smoothstep(0.7, 1.0, share))


## Put the cue down without a strike, whatever the hand is doing.
func cancel() -> void:
	_active = false
	_finger = -1
	_set_pull(0.0)
