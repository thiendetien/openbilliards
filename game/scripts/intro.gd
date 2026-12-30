# Copyright (c) 2026 Bida Sim fork authors.
#
# intro.gd — the film camera. Short takes cut together: one reel when the game opens,
# one before a match, and slow ones that go round behind the menu. Any tap, click or key
# ends the first two. main.gd puts the real camera where view(), lens() and focus() say.
class_name Intro
extends CanvasLayer

signal over

const BARS := 0.085               # height of the black bars, of the picture's

const WINDOW := 3.5               # how much a window on the table shows across [m]

# A take: `t` how long [s]; `eye`, `look` the way of the camera and of what it looks at
# (world, from the middle of the cloth, the rack at z -0.65, the cue ball at +0.64);
# `lens` fov at both ends; `focus` how far away it is sharp at both ends, none: all over;
# `far` the z of the eye is a share of how deep the hall is there; `side` how far the
# camera steps to the left, to leave the left of the picture to the menu [m];
# `break` where the clock of the break stands when the take begins (0: the tip meets the
# ball) and how fast it runs; `cue` the cue is seen; `cut` no blink of black
# where it ends; `shake` the camera feels the hit.
const STRIKE := 2.02              # into the stroke [s]
const TAKES := {
	"stands": {"t": 4.6, "far": true, "lens": [46.0, 41.0],
		"eye": [Vector3(4.3, 1.95, 1.0), Vector3(3.3, 1.45, 0.66), Vector3(1.9, 0.98, 0.41), Vector3(0.55, 0.66, 0.30), Vector3(0.0, 0.52, 0.262)],
		"look": [Vector3(-0.9, 1.05, -1.2), Vector3(-0.6, 0.70, -0.9), Vector3(-0.35, 0.28, -0.4), Vector3(-0.1, 0.05, -0.2), Vector3(0.0, 0.0, -0.1)]},
	"crane": {"t": 2.8, "lens": [50.0, 40.0],
		"eye": [Vector3(2.7, 0.62, 2.3), Vector3(2.0, 0.44, 2.7), Vector3(1.1, 0.36, 2.9)],
		"look": [Vector3(-0.7, 0.55, -0.9), Vector3(-0.2, 0.18, -0.4), Vector3(0.0, 0.0, -0.3)]},
	"rack": {"t": 2.3, "lens": [30.0, 26.0], "focus": [0.62, 0.56],
		"eye": [Vector3(-0.50, 0.10, -0.24), Vector3(-0.10, 0.085, -0.08), Vector3(0.30, 0.095, -0.16)],
		"look": [Vector3(0.0, 0.028, -0.70), Vector3(0.0, 0.028, -0.68)]},
	# the break, from beside the long rail: the stroke, the hit, the 9 on its way down. All of
	# the hit at its real speed: held back for even a moment it looks as if the picture stuck
	"strike": {"t": STRIKE + 0.060, "lens": [34.0, 29.0], "break": [-STRIKE, 1.0], "cue": true, "cut": true, "focus": [0.52, 0.52],
		"eye": [Vector3(0.15, 0.16, 1.18), Vector3(0.20, 0.115, 1.15)],
		"look": [Vector3(0.38, 0.03, 0.50), Vector3(0.35, 0.03, 0.20)]},
	"burst": {"t": 1.25, "lens": [44.0, 52.0], "break": [0.055, 1.0], "shake": true,
		"eye": [Vector3(-0.33, 0.105, -0.97), Vector3(-0.47, 0.22, -1.14)],
		"look": [Vector3(0.04, 0.03, -0.60), Vector3(0.06, 0.0, -0.30)]},
	"nine": {"t": 1.6, "lens": [38.0, 34.0], "break": [1.12, 0.6],
		"eye": [Vector3(-1.02, 0.34, 1.50), Vector3(-0.95, 0.26, 1.54)],
		"look": [Vector3(-0.47, 0.0, 1.00), Vector3(-0.59, 0.0, 1.21)]},
	# behind the menu
	"slow crane": {"t": 13.0, "lens": [42.0, 42.0], "side": 0.85,
		"eye": [Vector3(2.7, 0.95, 3.0), Vector3(0.9, 0.80, 3.8), Vector3(-1.0, 0.70, 3.7)], "look": [Vector3(0.0, 0.10, -0.2), Vector3(0.0, 0.10, -0.2)]},
	"slow rack": {"t": 10.0, "lens": [30.0, 30.0], "focus": [0.66, 0.62], "side": 0.15,
		"eye": [Vector3(-0.42, 0.13, -0.10), Vector3(0.28, 0.11, -0.04)], "look": [Vector3(0.0, 0.04, -0.70), Vector3(0.0, 0.04, -0.70)]},
	"slow side": {"t": 13.0, "lens": [40.0, 40.0], "side": 0.85,
		"eye": [Vector3(-3.4, 0.55, 1.9), Vector3(-3.5, 0.70, 0.0), Vector3(-3.2, 0.60, -2.1)], "look": [Vector3(0.0, 0.05, 0.1), Vector3(0.0, 0.05, -0.1)]},
	"slow cue ball": {"t": 10.0, "lens": [28.0, 28.0], "focus": [0.46, 0.44], "side": 0.10,
		"eye": [Vector3(0.22, 0.10, 1.05), Vector3(-0.14, 0.09, 1.07)], "look": [Vector3(0.0, 0.04, 0.30), Vector3(0.0, 0.04, 0.30)]},
	# all the way round while a hall is being chosen
	"round": {"t": 48.0, "lens": [50.0, 50.0], "side": 1.55,
		"eye": [Vector3(2.9, 0.66, 3.7), Vector3(4.2, 0.66, 0.0), Vector3(2.9, 0.66, -3.7), Vector3(-2.9, 0.66, -3.7), Vector3(-4.2, 0.66, 0.0), Vector3(-2.9, 0.66, 3.7), Vector3(2.9, 0.66, 3.7)],
		"look": [Vector3(0.0, 0.05, 0.0), Vector3(0.0, 0.05, 0.0)]},
}
const REELS := {
	"opening": ["stands", "rack", "strike", "burst", "nine"],
	"match": ["rack", "crane", "stands"],
	"home": ["slow crane", "slow rack", "slow side", "slow cue ball"],
	"table": ["round"],
}

var _reel := ""
var _take := 0
var _at := 0.0                    # into this take [s]
var _loops := false
var _pressed := false            # a tap that began during the film
var _far := 9.4
var _black: ColorRect
var _plate: PanelContainer
var _small: Label
var _big: Label
var _bars: Array[ColorRect] = []
var _warm: Array = []             # takes to draw once behind the black: what a picture needs is loaded when first drawn
var _calm := 0                    # pictures in a row that came in time since
var _waited := 0.0
var _lengths := PackedFloat32Array()   # way of the eye up to each of STEPS places along a take
const STEPS := 96


func _ready() -> void:
	_black = _cover()
	_black.anchor_bottom = 1.0
	_black.modulate.a = 0.0
	for i in 2:
		_bars.append(_cover())
		_bars[i].anchor_right = 0.0       # _lay_out gives them their size
	_plate = PanelContainer.new()
	_plate.theme = UiKit.theme()
	_plate.add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.PANEL, 0.86), 3, Color.TRANSPARENT, 18))
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.modulate.a = 0.0
	var v := UiKit.vbox(0)
	_small = UiKit.label("", 20, UiKit.GOLD, UiKit.HEAD)
	_big = UiKit.label("", 34, UiKit.IVORY, UiKit.TITLE)
	v.add_child(_small)
	v.add_child(_big)
	_plate.add_child(v)
	add_child(_plate)
	set_process_input(false)


func _cover() -> ColorRect:
	var b := ColorRect.new()
	b.color = Color.BLACK
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.anchor_right = 1.0
	add_child(b)
	return b


## A reel from start to end, with bars, over everything; then `over`.
func play(reel: String, far: float, small := "", big := "") -> void:
	_start(reel, false, far)
	for take in REELS[reel].size():
		for share in [0.0, 0.5, 0.95]:
			_warm.append([take, share * TAKES[REELS[reel][take]]["t"]])
	_calm = 0
	_waited = 0.0
	layer = 12
	_small.text = small
	_big.text = big
	set_process_input(true)


## A reel round and round, under the menu.
func loop(reel: String, far := 9.4) -> void:
	if _reel == reel and _loops:
		return
	_start(reel, true, far)
	layer = 5
	set_process_input(false)


func _start(reel: String, loops: bool, far: float) -> void:
	_reel = reel
	_loops = loops
	_far = far
	_take = 0
	_at = 0.0
	_pressed = false
	_warm.clear()
	_measure()
	_black.modulate.a = 1.0
	_lay_out()


## One that somebody watches to the end or skips.
func playing() -> bool:
	return _reel != "" and not _loops


func rolling() -> bool:
	return _reel != ""


## Behind the black, nothing heard yet.
func warming() -> bool:
	return playing() and (not _warm.is_empty() or _calm < 8)


## How far that is, 1 when the film runs.
func warmed() -> float:
	if not warming():
		return 1.0
	return 0.99 * (1.0 - _warm.size() / (REELS[_reel].size() * 3.0))


func stop() -> void:
	_reel = ""
	_warm.clear()
	_loops = false
	set_process_input(false)
	_lay_out()


func _process(delta: float) -> void:
	if _reel == "" and _black.modulate.a > 0.0:       # what comes after the film fades in
		_black.modulate.a = maxf(_black.modulate.a - delta * 2.5, 0.0)


func advance(delta: float) -> void:
	if warming():
		_waited += delta
		if not _warm.is_empty():
			var w: Array = _warm.pop_front()
			_go_to(w[0], w[1])
		else:
			_calm = _calm + 1 if delta < 0.022 else 0
			if _waited > 1.5:             # a slow machine: this is as smooth as it gets
				_calm = 8
			_go_to(0, 0.0)
		_black.modulate.a = 1.0
		return
	_at += minf(delta, 0.05)       # a hitch while things load must not jump the camera
	if _at >= _now()["t"]:
		var next := _take + 1
		if next >= REELS[_reel].size():
			next = 0
			if not _loops:
				_finish()
				return
		_go_to(next, minf(_at - _now()["t"], 0.05))
	_lay_out()


func _go_to(take: int, at: float) -> void:
	_at = at
	if take != _take:
		_take = take
		_measure()


func _finish() -> void:
	stop()
	_black.modulate.a = 1.0
	over.emit()


func _now() -> Dictionary:
	return TAKES[REELS[_reel][_take]]


func _lay_out() -> void:
	var film := playing()
	for b in _bars:
		b.visible = film
	_plate.visible = film and _big.text != ""
	if _reel == "":
		return
	# in from black, a blink of it at each cut, out at the end
	var long: float = _now()["t"]
	var first := _take == 0
	var last: bool = _take == REELS[_reel].size() - 1
	var single: bool = REELS[_reel].size() == 1
	var dip := 0.45 if _loops else 0.10
	var dark := 1.0 - smoothstep(0.0, 0.6 if first and not _loops else dip, _at)
	if _reel == "opening" and first:
		dark = 0.0                        # the splash dissolves into it (curtain.gd)
	if _take > 0 and TAKES[REELS[_reel][_take - 1]].has("cut"):
		dark = 0.0
	if not _now().has("cut"):
		dark = maxf(dark, smoothstep(long - (0.35 if last and not _loops else dip), long, _at))
	_black.modulate.a = minf(_black.modulate.a, dark) if single else dark
	if not film:
		return
	var size := get_viewport().get_visible_rect().size
	for i in 2:
		var h := size.y * BARS
		_bars[i].position = Vector2(0, 0 if i == 0 else size.y - h)
		_bars[i].size = Vector2(size.x, h)
	var gone := _at
	var left := -_at
	for i in REELS[_reel].size():
		var t: float = TAKES[REELS[_reel][i]]["t"]
		gone += t if i < _take else 0.0
		left += t if i >= _take else 0.0
	var slide := smoothstep(0.6, 1.2, gone) * smoothstep(0.7, 1.2, left)
	_plate.modulate.a = slide
	_plate.position = Vector2(maxf(UiKit.safe_inset().x, 0.0) + 40.0 * slide, size.y * (1.0 - BARS) - _plate.size.y - 28.0)


# ---- the camera ------------------------------------------------------------------
func view() -> Transform3D:
	var u := _share()
	var eye := _eye(u)
	var look := _along(_now()["look"], u)
	if _now().has("shake"):
		var hit := 0.0045 * exp(-_at * 7.0) * smoothstep(0.03, 0.05, _at)
		look += Vector3(sin(_at * 97.0), sin(_at * 121.0 + 1.0), 0.0) * hit
	return Transform3D.IDENTITY.translated(eye).looking_at(look, Vector3.UP)


func lens() -> float:
	var l: Array = _now()["lens"]
	return lerpf(l[0], l[1], _way())


## How far off the picture is sharp [m]; 0: everywhere. It is pulled from one thing to the other.
func focus() -> float:
	if not _now().has("focus"):
		return 0.0
	var f: Array = _now()["focus"]
	return lerpf(f[0], f[1], smoothstep(0.35, 0.75, _at / _now()["t"]))


## Points the camera so that what it looks at stands in the middle of a window of the screen
## (`w`, in shares of it) and the whole table fits in that. `shape`: width over height.
func look_through(cam: Camera3D, w: Rect2, shape: float) -> void:
	var u := _share()
	var eye := _eye(u)
	var to := _along(_now()["look"], u) - eye
	var tall := maxf(tan(deg_to_rad(lens()) * 0.5), WINDOW / (2.0 * w.size.x * shape * to.length()))
	var mid := w.get_center() * 2.0 - Vector2.ONE
	var d := Vector3(mid.x * tall * shape, -mid.y * tall, -1.0).normalized()      # where it must lie for the camera
	to = to.normalized()
	var pitch := asin(clampf(to.y / Vector2(d.y, d.z).length(), -1.0, 1.0)) - atan2(d.y, -d.z)
	var v := Basis(Vector3.RIGHT, pitch) * d
	cam.global_transform = Transform3D(Basis(Vector3.UP, atan2(to.x, to.z) - atan2(v.x, v.z)) * Basis(Vector3.RIGHT, pitch), eye)
	cam.fov = rad_to_deg(atan(tall)) * 2.0
	cam.h_offset = 0.0


func side() -> float:
	return _now().get("side", 0.0)


## Where the break has got to [s], before 0 the cue is still on its way; -INF: this take
## shows none.
func break_clock() -> float:
	if not _now().has("break"):
		return -INF
	return _now()["break"][0] + _now()["break"][1] * _at


## How far the tip is from the ball [m], below 0 it follows through; INF: no cue to see.
func pull() -> float:
	if not _now().has("cue"):
		return INF
	const BACK := 0.30
	const SWING := 0.085          # the way forward [s]
	var left := STRIKE - _at
	if left <= 0.0:
		return -0.16 * (1.0 - exp(left * 26.0))
	if left < SWING:                        # from rest, and at the ball as fast as it leaves
		var u := 1.0 - left / SWING
		return BACK * (1.0 - u * u)
	var feel := 0.09 * sin(PI * clampf((_at - 0.10) / 0.75, 0.0, 1.0)) ** 2.0         # once to and fro
	return 0.015 + feel + (BACK - 0.015) * smoothstep(0.95, STRIKE - SWING - 0.12, _at)


## How much of the way is behind it. A film moves a little slower at both ends of a take but
## never comes to a stop: a camera that halts at every cut looks as if the picture stuck.
func _way() -> float:
	var x := clampf(_at / _now()["t"], 0.0, 1.0)
	return x if _loops else lerpf(x, x * x * (3.0 - 2.0 * x), 0.35)


## `u` runs from 0 to 1 past points that lie unevenly far apart; this gives the one at which
## the eye has gone that share of its way, so that it moves evenly.
func _share() -> float:
	var all := _lengths[STEPS]
	var want := _way() * all
	if all < 0.001:
		return _way()
	var i := clampi(_lengths.bsearch(want) - 1, 0, STEPS - 1)
	return (i + clampf((want - _lengths[i]) / maxf(_lengths[i + 1] - _lengths[i], 0.00001), 0.0, 1.0)) / STEPS


func _measure() -> void:
	_lengths.resize(STEPS + 1)
	_lengths[0] = 0.0
	var before := _eye(0.0)
	for i in STEPS:
		var at := _eye((i + 1.0) / STEPS)
		_lengths[i + 1] = _lengths[i] + before.distance_to(at)
		before = at


func _eye(u: float) -> Vector3:
	var eye := _along(_now()["eye"], u)
	if _now().has("far"):
		eye.z *= _far
	return eye


func _along(points: Array, share: float) -> Vector3:
	var last := points.size() - 1
	var u := share * last
	var i := mini(int(u), last - 1)
	var closed: bool = points[0] == points[last] and last > 1
	var before: Vector3 = points[i - 1] if i > 0 else (points[last - 1] if closed else points[0] * 2.0 - points[1])
	var after: Vector3 = points[i + 2] if i + 2 <= last else (points[1] if closed else points[last] * 2.0 - points[last - 1])
	return (points[i] as Vector3).cubic_interpolate(points[i + 1], before, after, u - i)


func _input(ev: InputEvent) -> void:
	get_viewport().set_input_as_handled()     # nothing reaches the table meanwhile
	if warming():
		return
	if ev is InputEventKey:
		if ev.is_pressed() and not ev.is_echo():
			_finish()
	elif ev is InputEventScreenTouch or ev is InputEventMouseButton:
		# on letting go, and only of a tap made during the film: the tail of the tap that
		# started it must not end it, nor the head of this one land on the table
		if ev.is_pressed():
			_pressed = true
		elif _pressed:
			_finish()
