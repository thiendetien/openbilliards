# Copyright (c) 2026 Bida Sim fork authors.
#
# intro.gd — the film camera. Short takes cut together: one reel when the game opens,
# one before a match, and slow ones that go round behind the menu. Any tap, click or key
# ends the first two. main.gd puts the real camera where view(), lens() and focus() say.
class_name Intro
extends CanvasLayer

signal over

const BARS := 0.11                # height of the black bars, of the picture's

const WINDOW := 3.5               # how much a window on the table shows across [m]

# A take: `t` how long [s]; `eye`, `look` the way of the camera and of what it looks at
# (world, from the middle of the cloth, the rack at z -0.65, the cue ball at +0.64);
# `lens` fov at both ends; `focus` how far away it is sharp at both ends, none: all over;
# `pull` from when to when that changes, in shares of the take;
# `far` the z of the eye is a share of how deep the hall is there; `side` how far the
# camera steps to the left, to leave the left of the picture to the menu [m];
# `shot` which stroke of film_shots.gd it shows, none: the break; `break` where the clock of
# that stands when the take begins (0: the tip meets the ball) and how fast it runs; `cue` the
# cue is seen, drawn back this far [m] and this long on its way forward [s]; `cut` no blink of black
# where it ends; `shake` when the camera feels a hit [s]; `rush` it gets faster and faster
# and stops dead; `smear` how much of a blur its speed gives; `house` the lights round the table at
# both ends, all up again with the `shake`; `title` the name of the game instead of the table.
const STRIKE := 1.901             # into the stroke [s]
# The opening is cut to its music, 120 beats a minute: every take ends on a beat. The rack
# bursts at 8 s (0.099 s after the tip has met the ball); three balls drop at 10.5, 12 and 12.5;
# at 14 the song breaks off and the hall goes dark, and with the 9, at 19.5, both come back. The
# name of the game comes with the last note, at 21.5; the end is at 23.5.
const SONGS := {"opening": "res://assets/music/opening.ogg"}
# A PC draws it live: nothing is as sharp. For phones and tablets its pictures were taken once, at the
# Ultra level, and are only played (tools/film_opening.sh). They end where the name of the game comes.
# The engine unpacks a film on one core, and one core is not enough for so many lines: it is cut into
# bands, one under the other, and each has a thread. What the black bars cover is left out.
const FILM := "res://assets/film/%d.ogv"
const BANDS := 4
const BAND := 0.2                 # height of one, of the picture's; they begin half of one below its top
const PICTURE := Vector2(1920, 1080)
const SONG_LEVEL := -4.0          # [dB]: the balls are heard over it
const TAKES := {
	"stands": {"t": 2.5, "far": true, "lens": [46.0, 41.0],
		"eye": [Vector3(4.3, 1.95, 1.0), Vector3(3.3, 1.45, 0.66), Vector3(1.9, 0.98, 0.41), Vector3(0.55, 0.66, 0.30), Vector3(0.0, 0.52, 0.262)],
		"look": [Vector3(-0.9, 1.05, -1.2), Vector3(-0.6, 0.70, -0.9), Vector3(-0.35, 0.28, -0.4), Vector3(-0.1, 0.05, -0.2), Vector3(0.0, 0.0, -0.1)]},
	"crane": {"t": 2.8, "lens": [50.0, 40.0],
		"eye": [Vector3(2.7, 0.62, 2.3), Vector3(2.0, 0.44, 2.7), Vector3(1.1, 0.36, 2.9)],
		"look": [Vector3(-0.7, 0.55, -0.9), Vector3(-0.2, 0.18, -0.4), Vector3(0.0, 0.0, -0.3)]},
	"rack": {"t": 1.0, "lens": [30.0, 26.0], "focus": [0.62, 0.56],
		"eye": [Vector3(-0.50, 0.10, -0.24), Vector3(-0.10, 0.085, -0.08), Vector3(0.30, 0.095, -0.16)],
		"look": [Vector3(0.0, 0.028, -0.70), Vector3(0.0, 0.028, -0.68)]},
	# close over the black wood of the rail, where the lamp slides along
	"rail": {"t": 1.5, "lens": [46.0, 42.0],
		"eye": [Vector3(0.82, 0.17, 1.24), Vector3(0.80, 0.15, 0.78)],
		"look": [Vector3(0.71, 0.03, 0.96), Vector3(0.71, 0.03, 0.54)]},
	"cue ball": {"t": 1.0, "lens": [31.0, 27.0], "focus": [0.40, 1.75],
		"eye": [Vector3(0.62, 0.075, 1.02), Vector3(0.67, 0.070, 0.97)],
		"look": [Vector3(0.24, 0.035, 0.10), Vector3(0.23, 0.035, 0.05)]},
	# the break, from beside the long rail: the stroke and the hit. All of the hit at its real
	# speed: held back for even a moment it looks as if the picture stuck
	"strike": {"t": STRIKE + 0.060, "lens": [34.0, 29.0], "break": [-STRIKE, 1.0], "cue": [0.30, 0.085], "cut": true, "focus": [0.52, 0.52],
		"eye": [Vector3(0.15, 0.16, 1.18), Vector3(0.20, 0.115, 1.15)],
		"look": [Vector3(0.38, 0.03, 0.50), Vector3(0.35, 0.03, 0.20)]},
	"burst": {"t": 1.039, "lens": [44.0, 52.0], "break": [0.055, 1.0], "shake": 0.0,
		"eye": [Vector3(-0.33, 0.105, -0.97), Vector3(-0.47, 0.22, -1.14)],
		"look": [Vector3(0.04, 0.03, -0.60), Vector3(0.06, 0.0, -0.30)]},
	"after": {"t": 1.0, "lens": [44.0, 41.0], "break": [1.094, 1.0],
		"eye": [Vector3(1.45, 0.50, 1.95), Vector3(1.75, 0.70, 2.28)],
		"look": [Vector3(0.0, 0.0, 0.10), Vector3(0.0, 0.02, -0.05)]},
	# three balls in a row
	"the 3": {"t": 1.0, "shot": "3", "focus": [0.90, 1.05], "lens": [44.0, 41.0], "break": [-0.340, 1.0], "cue": [0.24, 0.10], "cut": true,
		"eye": [Vector3(0.38, 0.23, 1.20), Vector3(0.32, 0.20, 1.22)],
		"look": [Vector3(-0.47, 0.00, 0.95), Vector3(-0.50, 0.00, 1.00)]},
	"the 4": {"t": 1.25, "shot": "4", "focus": [1.80, 1.00], "lens": [50.0, 46.0], "break": [-0.527, 1.0], "cue": [0.24, 0.10], "cut": true,
		"eye": [Vector3(1.10, 0.60, 0.60), Vector3(1.14, 0.52, 0.46)],
		"look": [Vector3(0.10, 0.00, -0.16), Vector3(0.28, 0.00, -0.10)]},
	"the 5": {"t": 0.75, "shot": "5", "focus": [0.66, 0.45], "lens": [40.0, 36.0], "break": [-0.078, 1.0], "cue": [0.28, 0.09], "shake": 0.25, "cut": true,
		"eye": [Vector3(-0.84, 0.19, -1.60), Vector3(-0.81, 0.17, -1.56)],
		"look": [Vector3(-0.42, 0.00, -0.88), Vector3(-0.46, 0.00, -0.96)]},
	# down the table, faster and faster, past the cue ball, and dead in front of the 9
	"rush": {"t": 1.0, "shot": "9", "house": [1.0, 0.70], "smear": 0.16, "lens": [62.0, 30.0], "break": [-9.0, 1.0], "rush": true, "cut": true,
		"eye": [Vector3(-0.30, 0.42, -1.35), Vector3(0.03, 0.17, -0.35), Vector3(0.155, 0.072, 0.44)],
		"look": [Vector3(0.10, 0.0, 0.10), Vector3(0.28, 0.03, 0.70), Vector3(0.30, 0.030, 0.75)]},
	# then nothing but that
	"the 9": {"t": 1.5, "shot": "9", "house": [0.70, 0.22], "lens": [30.0, 25.0], "break": [-3.0, 1.0], "focus": [0.31, 0.29], "cut": true,
		"eye": [Vector3(0.155, 0.072, 0.44), Vector3(0.168, 0.066, 0.465)],
		"look": [Vector3(0.30, 0.030, 0.75), Vector3(0.30, 0.030, 0.75)]},
	# from the other end of the table, and thin
	"the last stroke": {"t": 1.75, "shot": "9", "house": [0.22, 0.22], "lens": [36.0, 25.0], "break": [-1.0, 1.0], "cue": [0.16, 0.14], "cut": true, "focus": [0.52, 2.10],
		"eye": [Vector3(0.06, 0.17, -1.42), Vector3(0.09, 0.15, -1.36)],
		"look": [Vector3(0.20, 0.01, -0.80), Vector3(0.21, 0.01, -0.62), Vector3(0.27, 0.02, 0.60)]},
	"it rolls": {"t": 1.0, "shot": "9", "house": [0.22, 0.16], "focus": [0.66, 0.76], "lens": [36.0, 33.0], "break": [0.75, 1.0], "cut": true,
		"eye": [Vector3(-0.02, 0.16, 0.20), Vector3(-0.16, 0.14, 0.36)],
		"look": [Vector3(0.22, 0.01, 0.80), Vector3(-0.07, 0.01, 0.96), Vector3(-0.38, 0.01, 1.13)]},
	# up to the camera behind the pocket, along its jaw, and down
	"it falls": {"t": 1.75, "shot": "9", "house": [0.16, 0.10], "focus": [0.80, 0.42], "pull": [0.05, 0.60], "lens": [38.0, 29.0], "break": [1.75, 0.744], "shake": 1.25, "cut": true,
		"eye": [Vector3(-0.97, 0.21, 1.50), Vector3(-0.92, 0.20, 1.46)],
		"look": [Vector3(-0.44, 0.01, 1.13), Vector3(-0.62, 0.0, 1.265)]},
	# and out, back up to the seats, to the name of the game
	"leave": {"t": 1.5, "shot": "9", "far": true, "smear": 0.035, "lens": [40.0, 50.0], "break": [3.052, 1.0], "cut": true,
		"eye": [Vector3(0.90, 0.55, 0.30), Vector3(1.90, 0.88, 0.46), Vector3(3.30, 1.35, 0.72)],
		"look": [Vector3(0.00, 0.00, -0.10), Vector3(-0.20, 0.15, -0.30), Vector3(-0.40, 0.40, -0.60)]},
	"title": {"t": 2.0, "shot": "9", "title": true, "lens": [40.0, 40.0],
		"eye": [Vector3(0.0, 3.0, 0.1), Vector3(0.0, 3.0, 0.1)], "look": [Vector3.ZERO, Vector3.ZERO]},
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
	"opening": ["stands", "rail", "cue ball", "rack", "strike", "burst", "after",
		"the 3", "the 4", "the 5", "rush",
		"the 9", "the last stroke", "it rolls", "it falls", "leave", "title"],
	"match": ["rack", "crane", "stands"],
	"home": ["slow crane", "slow rack", "slow side", "slow cue ball"],
	"table": ["round"],
}

var _reel := ""
var _take := 0
var _at := 0.0                    # into this take [s]
var _loops := false
var whole := false               # this one is watched to its end: nothing skips it
var _pressed := false            # a tap that began during the film
var _far := 9.4
var _black: ColorRect
var _plate: PanelContainer
var _small: Label
var _big: Label
var _bars: Array[ColorRect] = []
var _warm: Array = []             # takes to draw once behind the black: what a picture needs is loaded when first drawn
var _of := 1                      # how many those were
var _calm := 0                    # pictures in a row that came in time since
var _waited := 0.0
var _step := 0.0                  # how long the picture before took [s]
var _film := Control.new()
var _bands: Array[VideoStreamPlayer] = []
var _smear := ColorRect.new()
var _title := TextureRect.new()
var _held := TextureRect.new()    # the screen as it was, kept up until the film can run
var _holding := false
var _held_for := 0.0
var _word: Label
var _song := AudioStreamPlayer.new()
var _fade: Tween
var _lengths := PackedFloat32Array()   # way of the eye up to each of STEPS places along a take
const STEPS := 96


func _ready() -> void:
	_film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_film.visible = false
	add_child(_film)
	for i in BANDS:
		var b := VideoStreamPlayer.new()
		b.expand = true
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.process_thread_group = Node.PROCESS_THREAD_GROUP_SUB_THREAD
		_film.add_child(b)
		_bands.append(b)
	_smear.material = ShaderMaterial.new()
	_smear.material.shader = preload("res://shaders/rush.gdshader")
	_smear.set_anchors_preset(Control.PRESET_FULL_RECT)
	_smear.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_smear.visible = false
	add_child(_smear)
	_title.texture = Curtain.PICTURE
	_title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.visible = false
	add_child(_title)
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
	_held.set_anchors_preset(Control.PRESET_FULL_RECT)
	_held.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_held.visible = false
	add_child(_held)
	_word = UiKit.label("Đang vào bàn", 24, UiKit.IVORY)
	_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_word.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_word.offset_left = -300.0
	_word.offset_right = 300.0
	_word.offset_top = -90.0
	_word.offset_bottom = -50.0
	_held.add_child(_word)
	_song.volume_db = SONG_LEVEL
	add_child(_song)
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
	# before a match all but the hall has been drawn behind the menu already
	# (and at the start that is done here; a finished film needs none of it, but the match after it does)
	var played := reel == "opening" and finished()
	for take: String in ["stands", "strike", "rack"] if played else REELS[reel]:
		for share: float in [0.0, 0.5, 0.95] if reel == "opening" and not played else [0.5]:
			_warm.append([REELS[reel].find(take), share * TAKES[take]["t"]])
	_of = _warm.size()
	if played:
		for i in BANDS:
			_bands[i].stream = load(FILM % i)
	_calm = 0
	_waited = 0.0
	layer = 12
	_small.text = small
	_big.text = big
	set_process_input(true)


## For tools/film_opening.gd: a reel that is moved by hand.
func shoot(reel: String, far: float) -> void:
	_start(reel, false, far)


func turn_to(take: String, at: float) -> void:
	_go_to(REELS[_reel].find(take), at)
	_lay_out()
	for c: Control in [_black, _title, _bars[0], _bars[1]]:
		c.visible = false


## The screen stays as it is, whatever goes on behind it, until the film runs or let_go().
func hold() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_held.texture = ImageTexture.create_from_image(get_viewport().get_texture().get_image())
	_held.modulate.a = 1.0
	_held.mouse_filter = Control.MOUSE_FILTER_STOP
	_held.visible = true
	_word.modulate.a = 0.0
	_holding = true
	_held_for = 0.0
	layer = 12


## It dissolves into what is there now.
func let_go() -> void:
	_holding = false
	_held.mouse_filter = Control.MOUSE_FILTER_IGNORE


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
	whole = false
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
	return playing() and (not _warm.is_empty() or _calm < (8 if _reel == "opening" else 4))


## The opening is a finished film on this device.
static func finished() -> bool:
	return GameSettings.mobile()


## What is seen is the finished film, nothing of the table.
func screening() -> bool:
	return playing() and _bands[0].stream != null and not warming()


## How far that is, 1 when the film runs.
func warmed() -> float:
	if not warming():
		return 1.0
	return 0.99 * (1.0 - _warm.size() / float(_of))


func stop() -> void:
	_hush()
	for b in _bands:
		b.stop()
		b.stream = null
	if _film.visible:
		_film.visible = false
		Engine.print_error_messages = true
	let_go()
	_reel = ""
	_warm.clear()
	_loops = false
	set_process_input(false)
	_lay_out()


## The song dies away quickly: the film was left before its end.
func _hush() -> void:
	if not playing() or not _song.playing or (_fade and _fade.is_running()):
		return
	_fade = create_tween()
	_fade.tween_property(_song, "volume_db", -50.0, 0.35)
	_fade.tween_callback(_song.stop)


## The pictures follow the clock of the film. Only when they are well off: a speed that always
## changes a little would show one picture twice and leave another out.
func _screen() -> void:
	if not _film.visible:
		_film.visible = true
		# a Control on a thread is told off for it at every picture, though all goes well
		Engine.print_error_messages = false
		for b in _bands:
			b.play()
	var here := _at
	for i in _take:
		here += TAKES[REELS[_reel][i]]["t"]
	var off := here - _bands[0].stream_position
	for b in _bands:                      # all the same: they must never come apart
		b.speed_scale = 1.0 if absf(off) < 0.030 else 1.0 + clampf(off, -0.15, 0.25)


## Starts the song with the film, and from then on lets the film run after it: `delta`, a little
## longer or shorter, so that the cuts stay on the beat however the pictures come in.
func _in_time(delta: float) -> float:
	if not playing() or not SONGS.has(_reel):
		return delta
	if _take == 0 and _at == 0.0:
		if _fade:
			_fade.kill()
		_song.stream = load(SONGS[_reel])
		_song.volume_db = SONG_LEVEL
		_song.play()
		return delta
	if not _song.playing:
		return delta
	var here := _at + delta
	for i in _take:
		here += TAKES[REELS[_reel][i]]["t"]
	var heard := _song.get_playback_position() + AudioServer.get_time_since_last_mix()
	return delta + clampf((heard - here) * 0.2, -delta * 0.5, delta)


func _process(delta: float) -> void:
	if _held.visible:
		_held_for += delta
		_word.modulate.a = smoothstep(0.4, 0.7, _held_for)      # a short wait does not need to be explained
		if not _holding:
			_held.modulate.a -= minf(delta, 0.034) / 0.35
			if _held.modulate.a <= 0.0:
				_held.visible = false
				_held.texture = null
	if _reel == "" and _black.modulate.a > 0.0:       # what comes after the film fades in
		_black.modulate.a = maxf(_black.modulate.a - delta * 2.5, 0.0)


func advance(delta: float) -> void:
	if warming():
		_waited += delta
		if not _warm.is_empty():
			var w: Array = _warm.pop_front()
			_go_to(w[0], w[1])
		else:
			# even is enough: a device that draws 30 a second is as ready as one that draws 60
			_calm = _calm + 1 if delta < maxf(0.022, _step * 1.3) else 0
			if _waited > (1.5 if _reel == "opening" else 0.6):             # a slow machine: this is as smooth as it gets
				_calm = 8
			_go_to(0, 0.0)
		_step = delta
		_black.modulate.a = 1.0
		return
	if _holding:
		let_go()
	_at += _in_time(minf(delta, 0.05))       # a hitch while things load must not jump the camera
	if _at >= _now()["t"]:
		var next := _take + 1
		if next >= REELS[_reel].size():
			next = 0
			if not _loops:
				_finish(true)
				return
		_go_to(next, minf(_at - _now()["t"], 0.05))
	if screening():
		_screen()
	_lay_out()


func _go_to(take: int, at: float) -> void:
	_at = at
	if take != _take:
		_take = take
		_measure()


## `ended`: it ran to its end, and the last note may ring on into the menu.
func _finish(ended := false) -> void:
	if ended:
		_reel = ""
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
	_smear.visible = film and _now().has("smear") and not _film.visible and GameSettings.level() != "low"
	if _smear.visible:
		var u := clampf(_at / _now()["t"], 0.0, 1.0)
		_smear.material.set_shader_parameter("smear", _now()["smear"] * (u * u if _now().has("rush") else 1.0))
	_title.visible = film and _now().has("title")
	if _title.visible:                    # it lands with the note, and drifts on
		_title.pivot_offset = _title.size * 0.5
		_title.scale = Vector2.ONE * (1.03 - 0.01 * _at + 0.22 * exp(-_at * 14.0))
	if _reel == "":
		return
	# in from black, a blink of it at each cut, out at the end
	var long: float = _now()["t"]
	var first := _take == 0
	var last: bool = _take == REELS[_reel].size() - 1
	var single: bool = REELS[_reel].size() == 1
	var dip := 0.45 if _loops else 0.10
	var dark := 1.0 - smoothstep(0.0, 0.6 if first and not _loops else dip, _at)
	if first and (_reel == "opening" or _held.visible):
		dark = 0.0                        # the splash (curtain.gd) or the menu dissolves into it
	if _take > 0 and TAKES[REELS[_reel][_take - 1]].has("cut"):
		dark = 0.0
	if not _now().has("cut"):
		dark = maxf(dark, smoothstep(long - (0.35 if last and not _loops else dip), long, _at))
	_black.modulate.a = minf(_black.modulate.a, dark) if single else dark
	if not film:
		return
	var size := get_viewport().get_visible_rect().size
	var h := size.y * BARS
	if _film.visible:                     # its picture fills the screen; on a long one the bars get thin, before anything is cut off
		_film.size = PICTURE * maxf(size.x / PICTURE.x, size.y / PICTURE.y)
		_film.position = (size - _film.size) * 0.5
		var sharp := get_viewport().get_screen_transform().get_scale().y
		for i in BANDS:                   # from one whole pixel to another: no line between them
			var top := roundf((_film.position.y + _film.size.y * BAND * (0.5 + i)) * sharp) / sharp - _film.position.y
			var end := roundf((_film.position.y + _film.size.y * BAND * (1.5 + i)) * sharp) / sharp - _film.position.y
			_bands[i].position = Vector2(0.0, top)
			_bands[i].size = Vector2(_film.size.x, end - top)
		h = maxf(size.y - _film.size.y * (1.0 - 2.0 * BARS), 0.0) * 0.5
	for i in 2:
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
		var since: float = maxf(_at - _now()["shake"], 0.0)
		var hit := 0.0045 * exp(-since * 7.0) * smoothstep(0.03, 0.05, since)
		look += Vector3(sin(_at * 97.0), sin(_at * 121.0 + 1.0), 0.0) * hit
	return Transform3D.IDENTITY.translated(eye).looking_at(look, Vector3.UP)


func lens() -> float:
	var l: Array = _now()["lens"]
	return lerpf(l[0], l[1], _way())


## The lights of the hall round the table (Hall.dusk).
func house() -> float:
	if _reel == "" or not _now().has("house"):
		return 1.0
	var h: Array = _now()["house"]
	var now := lerpf(h[0], h[1], smoothstep(0.0, 1.0, _at / _now()["t"]))
	return lerpf(now, 1.0, smoothstep(0.0, 0.12, _at - _now()["shake"])) if _now().has("shake") else now


## How far off the picture is sharp [m]; 0: everywhere. It is pulled from one thing to the other.
func focus() -> float:
	if not _now().has("focus"):
		return 0.0
	var f: Array = _now()["focus"]
	var when: Array = _now().get("pull", [0.35, 0.75])
	return lerpf(f[0], f[1], smoothstep(when[0], when[1], _at / _now()["t"]))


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


## Which stroke of film_shots.gd the take shows.
func shot() -> String:
	return _now().get("shot", "break")


## Where that has got to [s], before 0 the cue is still on its way; -INF: the balls just lie.
func break_clock() -> float:
	if not _now().has("break"):
		return -INF
	return _now()["break"][0] + _now()["break"][1] * _at


## How far the tip is from the ball [m], below 0 it follows through; INF: no cue to see.
func pull() -> float:
	if not _now().has("cue"):
		return INF
	var back: float = _now()["cue"][0]
	var swing: float = _now()["cue"][1]
	var left := -break_clock()
	if left <= 0.0:
		return -0.53 * back * (1.0 - exp(left * 26.0))
	if left < swing:                        # from rest, and at the ball as fast as it leaves
		var u := 1.0 - left / swing
		return back * (1.0 - u * u)
	var feel := 0.3 * back * sin(PI * clampf((STRIKE - 0.10 - left) / 0.75, 0.0, 1.0)) ** 2.0         # once to and fro
	return 0.015 + feel + (back - 0.015) * (1.0 - smoothstep(swing + 0.12, 0.951, left))


## How much of the way is behind it. A film moves a little slower at both ends of a take but
## never comes to a stop: a camera that halts at every cut looks as if the picture stuck.
func _way() -> float:
	var x := clampf(_at / _now()["t"], 0.0, 1.0)
	if _now().has("rush"):
		return x * x * x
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
	if warming() or whole:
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
