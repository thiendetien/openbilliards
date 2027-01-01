# Copyright (c) 2026 Bida Sim fork authors.
#
# challenger.gd — the page of a cup: on the left the whole draw, everybody in it with their face, and on the
# right, large, whoever the player meets next, drawn in a few strokes, coming slowly nearer.
class_name Challenger
extends Control

const GROUND := Color("0b0a09")

var beaten := false
var _face: Texture2D
var _t := 0.0


func _init(who: String, lost := false) -> void:
	beaten = lost
	_face = Rivals.face(who)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_t += delta
	if _t < 14.0:
		queue_redraw()
	else:
		set_process(false)


static func _ease(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), GROUND)
	var come := _ease(_t / 0.7)
	var room := Rect2(size.x * 0.68, size.y * 0.17, size.x * 0.26, size.y * 0.50)
	var full := _face.get_size()
	full *= minf(room.size.x / full.x, room.size.y / full.y)
	var now := full * (0.92 + 0.05 * come + 0.03 * _ease(_t / 14.0))
	var mid := room.get_center() + Vector2(50.0 * (1.0 - come), 0)
	draw_texture_rect(_face, Rect2(mid - now * 0.5, now), false, Color(Color(0.50, 0.51, 0.53) if beaten else Color.WHITE, come))
	# the words lie on the shirt
	var low := Color(GROUND, 0.0)
	var x := size.x * 0.66
	draw_polygon(PackedVector2Array([Vector2(x, size.y * 0.48), Vector2(size.x, size.y * 0.48), Vector2(size.x, size.y * 0.66), Vector2(x, size.y * 0.66)]), PackedColorArray([low, low, GROUND, GROUND]))
	draw_rect(Rect2(x, size.y * 0.66, size.x - x, size.y * 0.34), GROUND)


## Words that come one letter after the other.
static func speak(l: Label, wait := 0.6) -> void:
	l.visible_ratio = 0.0
	var t := l.create_tween()
	t.tween_interval(wait)
	t.tween_property(l, "visible_ratio", 1.0, maxf(0.25, l.text.length() * 0.035))


## The draw: eight on the left, and who came through further right, up to the trophy. The player is the cue ball.
class Draw extends Control:
	const PITCH := 0.295       # of the width: from one round to the next
	var run: Dictionary
	var _heads := {}
	var _cup: Texture2D
	var _next := -1            # the seat the player meets now
	var _t := 0.0

	func _init(r: Dictionary) -> void:
		run = r
		_cup = Cup.picture(run["cup"])
		for i in range(1, 8):
			_heads[i] = Rivals.head(run["people"][i][0])
		if not run.has("out"):
			_next = run["rounds"][run["round"]][0][1]
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func _process(delta: float) -> void:
		_t += delta
		if _next >= 0:         # (only the ring round the next one moves)
			queue_redraw()

	func _place(r: int, k: int) -> Vector2:
		var row := (size.y - TOP) / 8.0
		return Vector2(_radius() + 4.0 + r * size.x * PITCH, TOP + row * (k + 0.5) * (1 << r))

	const TOP := 34.0

	func _radius() -> float:
		return minf((size.y - TOP) / 8.0 * 0.43, 30.0)

	func _draw() -> void:
		var rad := _radius()
		for r in 3:
			draw_string(UiKit.HEAD, Vector2(_place(r, 0).x - rad, 18), Lang.t(Cup.ROUNDS[r]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, size.x * PITCH, 18, UiKit.GOLD if r == run["round"] else UiKit.DIM)
		for r in 3:            # the lines lie under the faces
			for k in 8 >> r:
				var m: Array = _match_of(r, k / 2)
				var on: bool = not m.is_empty() and m[2] >= 0 and m[2 + k % 2] > m[3 - k % 2]
				var a := _place(r, k) + Vector2(rad, 0)
				var b := (_place(r + 1, k / 2) - Vector2(rad, 0)) if r < 2 else Vector2(_end(), _place(2, 0).y * 0.5 + _place(2, 1).y * 0.5)
				var c: Color = UiKit.GOLD if on and m[k % 2] == 0 else Color(1, 1, 1, 0.42) if on else Color(1, 1, 1, 0.13)
				var x := b.x - 14.0
				draw_polyline(PackedVector2Array([Vector2(maxf(a.x, x - 1.0), a.y), Vector2(x, a.y), Vector2(x, b.y), b]), c, 2.0)
		for r in 3:
			for k in 8 >> r:
				_one(r, k, rad)
		var w := _cup_size().x
		var h := _cup_size().y
		draw_texture_rect(_cup, Rect2(size.x - w, _place(1, 1).y * 0.5 + _place(1, 2).y * 0.5 - h * 0.5, w, h), false)

	func _cup_size() -> Vector2:
		var h := minf(size.y * 0.30, 150.0)
		return Vector2(h * _cup.get_width() / _cup.get_height(), h)

	## Where the last line ends, at the trophy.
	func _end() -> float:
		return size.x - _cup_size().x - 2.0

	func _match_of(r: int, k: int) -> Array:
		return run["rounds"][r][k] if r < run["rounds"].size() else []

	func _one(r: int, k: int, rad: float) -> void:
		var c := _place(r, k)
		var m := _match_of(r, k / 2)
		draw_circle(c, rad, Color("171614"), true, -1, true)
		if m.is_empty():
			draw_arc(c, rad, 0, TAU, 40, Color(1, 1, 1, 0.13), 1.5, true)
			return
		var seat: int = m[k % 2]
		var mine: int = m[2 + k % 2]
		var lost: bool = mine >= 0 and mine < m[3 - k % 2]
		if seat == 0:
			draw_circle(c, rad * 0.94, Color("efe9da") if not lost else Color("6f6b62"), true, -1, true)
			draw_circle(c - Vector2(rad, rad) * 0.32, rad * 0.20, Color(1, 1, 1, 0.9 if not lost else 0.2), true, -1, true)
		else:
			draw_texture_rect(_heads[seat], Rect2(c - Vector2(rad, rad) * 0.96, Vector2(rad, rad) * 1.92), false, Color(1, 1, 1, 0.34 if lost else 1.0))
		var now: bool = r == run["round"] and not run.has("out") and (seat == _next or seat == 0)
		draw_arc(c, rad, 0, TAU, 48, UiKit.GOLD if now else Color(1, 1, 1, 0.16 if lost else 0.45), 2.5 if now else 1.5, true)
		if now and seat == _next:
			var u := fmod(_t, 1.6) / 1.6
			draw_arc(c, rad + 9.0 * u, 0, TAU, 48, Color(UiKit.GOLD, 0.7 * (1.0 - u)), 2.0, true)
		var color: Color = UiKit.GOLD if now else Color(UiKit.DIM, 0.6) if lost else UiKit.IVORY
		var who: String = GameSettings.read("match/name1") if seat == 0 else run["people"][seat][0]
		var x := c.x + rad + 9.0
		var left := ((_place(r + 1, 0).x - rad) if r < 2 else _end()) - 14.0 - x - 30.0
		if left < 84.0:       # (no room beside it: the name goes below)
			draw_string(UiKit.HEAD, Vector2(c.x - rad, c.y + rad + 22), who, HORIZONTAL_ALIGNMENT_LEFT, _end() - 18.0 - c.x + rad, 20, color)
		else:
			draw_string(UiKit.HEAD, Vector2(x, c.y + 7), who, HORIZONTAL_ALIGNMENT_LEFT, left, 20, color)
		if mine >= 0:
			draw_string(UiKit.TITLE, Vector2(x + left, c.y + 8), str(mine), HORIZONTAL_ALIGNMENT_RIGHT, 22, 22, color)


## The cue somebody brings, lying down.
class Brought extends Control:
	var _art := []

	func _init(id: String, wide: float) -> void:
		_art = ["fore", "wrap", "sleeve"].map(func(p): return load("res://assets/cues/side/%s_%s.webp" % [p, id]))
		custom_minimum_size = Vector2(wide, wide * 0.098)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func _draw() -> void:
		var x := 0.0
		for i in 3:
			var w: float = [0.46, 0.36, 0.18][i] * size.x
			draw_texture_rect(_art[i], Rect2(x, 0, w + 0.5, size.x * 0.098), false)
			x += w
