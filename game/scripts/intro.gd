# Copyright (c) 2026 Bida Sim fork authors.
#
# intro.gd — the film camera. Short takes cut together: one reel when the game opens,
# one before a match, and slow ones that go round behind the menu. Any tap, click or key
# ends the first two. main.gd puts the real camera where view(), lens() and focus() say.
class_name Intro
extends CanvasLayer

signal over

const BARS := 0.085               # height of the black bars, of the picture's

# A take: `t` how long [s]; `eye`, `look` the way of the camera and of what it looks at
# (world, from the middle of the cloth, the rack at z -0.65, the cue ball at +0.64);
# `lens` fov at both ends; `focus` how far away it is sharp at both ends, none: all over;
# `far` the z of the eye is a share of how deep the hall is there; `side` how far the
# camera steps to the left, to leave the left of the picture to the menu [m];
# `slow` the break is struck, and runs at this share of its speed.
const TAKES := {
	"stands": {"t": 4.6, "far": true, "lens": [40.0, 43.0, 46.0, 44.0, 42.0],
		"eye": [Vector3(4.3, 1.95, 1.0), Vector3(3.3, 1.45, 0.66), Vector3(1.9, 0.98, 0.41), Vector3(0.55, 0.66, 0.30), Vector3(0.0, 0.52, 0.262)],
		"look": [Vector3(-0.9, 1.05, -1.2), Vector3(-0.6, 0.70, -0.9), Vector3(-0.35, 0.28, -0.4), Vector3(-0.1, 0.05, -0.2), Vector3(0.0, 0.0, -0.1)]},
	"crane": {"t": 2.8, "lens": [50.0, 40.0],
		"eye": [Vector3(2.7, 0.62, 2.3), Vector3(2.0, 0.44, 2.7), Vector3(1.1, 0.36, 2.9)],
		"look": [Vector3(-0.7, 0.55, -0.9), Vector3(-0.2, 0.18, -0.4), Vector3(0.0, 0.0, -0.3)]},
	"cue ball": {"t": 2.6, "lens": [27.0, 23.0], "focus": [0.42, 1.72],
		"eye": [Vector3(0.17, 0.078, 1.05), Vector3(0.05, 0.085, 1.03)],
		"look": [Vector3(0.02, 0.032, 0.40), Vector3(0.0, 0.030, -0.40)]},
	"rack": {"t": 2.4, "lens": [30.0, 26.0], "focus": [0.62, 0.56],
		"eye": [Vector3(-0.50, 0.10, -0.24), Vector3(-0.10, 0.085, -0.08), Vector3(0.30, 0.095, -0.16)],
		"look": [Vector3(0.0, 0.028, -0.70), Vector3(0.0, 0.028, -0.68)]},
	"break": {"t": 3.6, "lens": [36.0, 44.0], "slow": 0.20,
		"eye": [Vector3(0.36, 0.17, -1.10), Vector3(0.24, 0.24, -1.16), Vector3(0.12, 0.38, -1.22)],
		"look": [Vector3(0.0, 0.03, -0.45), Vector3(0.0, 0.0, -0.40)]},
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
	"opening": ["stands", "cue ball", "rack", "break"],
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


func _ready() -> void:
	_black = _cover()
	_black.anchor_bottom = 1.0
	_black.modulate.a = 0.0
	for i in 2:
		_bars.append(_cover())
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
	_black.modulate.a = 1.0
	_lay_out()


## One that somebody watches to the end or skips.
func playing() -> bool:
	return _reel != "" and not _loops


func rolling() -> bool:
	return _reel != ""


func stop() -> void:
	_reel = ""
	_loops = false
	set_process_input(false)
	_lay_out()


func _process(delta: float) -> void:
	if _reel == "" and _black.modulate.a > 0.0:       # what comes after the film fades in
		_black.modulate.a = maxf(_black.modulate.a - delta * 2.5, 0.0)


func advance(delta: float) -> void:
	_at += minf(delta, 0.05)       # a hitch while things load must not jump the camera
	if _at >= _now()["t"]:
		_at = 0.0
		_take += 1
		if _take >= REELS[_reel].size():
			_take = 0
			if not _loops:
				_finish()
				return
	_lay_out()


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
	var eye := _along(_now()["eye"])
	if _now().has("far"):
		eye.z *= _far
	return Transform3D.IDENTITY.translated(eye).looking_at(_along(_now()["look"]), Vector3.UP)


func lens() -> float:
	var l: Array = _now()["lens"]
	var u := _way() * (l.size() - 1)
	var i := mini(int(u), l.size() - 2)
	return lerpf(l[i], l[i + 1], u - i)


## How far off the picture is sharp [m]; 0: everywhere. It is pulled from one thing to the other.
func focus() -> float:
	if not _now().has("focus"):
		return 0.0
	var f: Array = _now()["focus"]
	return lerpf(f[0], f[1], smoothstep(0.35, 0.75, _at / _now()["t"]))


func side() -> float:
	return _now().get("side", 0.0)


## Where the slowed-down break has got to [s]; -1: this take shows none.
func break_clock() -> float:
	return _at * _now()["slow"] if _now().has("slow") else -1.0


func _way() -> float:
	var x := clampf(_at / _now()["t"], 0.0, 1.0)
	if _loops:
		return x
	return lerpf(x, x * x * (3.0 - 2.0 * x), 0.8 if _now().has("far") else 0.35)   # eases in and out


func _along(points: Array) -> Vector3:
	var last := points.size() - 1
	var u := _way() * last
	var i := mini(int(u), last - 1)
	var closed: bool = points[0] == points[last] and last > 1
	var before: Vector3 = points[i - 1] if i > 0 else (points[last - 1] if closed else points[0])
	var after: Vector3 = points[i + 2] if i + 2 <= last else (points[1] if closed else points[last])
	return (points[i] as Vector3).cubic_interpolate(points[i + 1], before, after, u - i)


func _input(ev: InputEvent) -> void:
	get_viewport().set_input_as_handled()     # nothing reaches the table meanwhile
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
