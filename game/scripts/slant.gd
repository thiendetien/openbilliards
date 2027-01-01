# Copyright (c) 2026 Bida Sim fork authors.
#
# slant.gd — the shape of everything one can press: a box that leans a little, its top and
# bottom edges alight like the boards round an arena. The box itself (a StyleBox, so any
# theme can use it), the light that runs along it, and a column whose rows keep one slope.
class_name Slant
extends RefCounted

const LEAN := 0.0875               # across for one down (5 degrees off upright): the whole menu hangs on it
# a card over the picture behind the page, which goes on moving in it
const GLASS := Color(0.07, 0.125, 0.16, 0.60)
const GLASS_LOW := Color(0.03, 0.06, 0.085, 0.72)
const BLUE := Color("58c4ee")      # the light
const BRIGHT := Color("9be8ff")    # of the one that is on
const SUN := Color("ffc93e")       # of the main button


## The four corners of a leaning box that has `r` as its place.
static func shape(r: Rect2) -> PackedVector2Array:
	var d := r.size.y * LEAN * 0.5
	return PackedVector2Array([r.position + Vector2(d, 0), Vector2(r.end.x + d, r.position.y), r.end - Vector2(d, 0), Vector2(r.position.x - d, r.end.y)])


## A strip of it between two heights, in two colours.
static func band(ci: RID, r: Rect2, from: float, to: float, a: Color, b: Color, x0 := 0.0, x1 := -1.0) -> void:
	var over := func(y: float) -> float: return r.position.x + (r.size.y * 0.5 - y) * LEAN
	if x1 < 0.0:
		x1 = r.size.x
	RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([
		Vector2(over.call(from) + x0, r.position.y + from), Vector2(over.call(from) + x1, r.position.y + from),
		Vector2(over.call(to) + x1, r.position.y + to), Vector2(over.call(to) + x0, r.position.y + to)]), PackedColorArray([a, a, b, b]))


## The two lit edges: a bright core, its glow outside and what of it falls on the face.
static func edges(ci: RID, r: Rect2, c: Color, power: float) -> void:
	if power <= 0.0:
		return
	var p := shape(r)
	var none := Color(c, 0.0)
	var reach := 6.0 + 9.0 * power
	var fall := minf(r.size.y * 0.42, 34.0)
	band(ci, r, 0.0, fall, Color(c, 0.30 * power), none)
	band(ci, r, r.size.y - fall, r.size.y, none, Color(c, 0.34 * power))
	for e in [[p[0], p[1], -1.0], [p[3], p[2], 1.0]]:
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		var out := Vector2(-LEAN * reach * e[2], reach * e[2])
		var soft := Vector2(reach, 0)
		var lit := Color(c, minf(0.42 * power, 0.9))
		for q in [[a, b, b + out, a + out, lit, lit], [a - soft, a, a + out, a - soft + out, none, lit], [b, b + soft, b + soft + out, b + out, lit, none]]:
			RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([q[0], q[1], q[2], q[3]]), PackedColorArray([q[4], q[5], none, none]))
		var core := c.lerp(Color.WHITE, 0.55)
		var side := Color(c, minf(0.55 + 0.45 * power, 1.0))
		RenderingServer.canvas_item_add_polyline(ci, PackedVector2Array([a, a.lerp(b, 0.5), b]), PackedColorArray([side, Color(core, side.a), side]), 2.0 + power, true)


## The face of a button. `high` and `low`: its colour at the top and the bottom; darker between.
class Box extends StyleBox:
	var high: Color
	var low: Color
	var light: Color
	var power: float
	var hollow := 0.35                 # how much darker the middle is

	func _init(p_high: Color, p_low: Color, p_light := Slant.BLUE, p_power := 0.6, pad := 16.0) -> void:
		high = p_high
		low = p_low
		light = p_light
		power = p_power
		content_margin_left = pad
		content_margin_right = pad
		content_margin_top = pad * 0.4
		content_margin_bottom = pad * 0.4

	func even() -> Box:
		hollow = 0.0
		return self

	func _draw(ci: RID, r: Rect2) -> void:
		var mid := high.lerp(low, 0.55).darkened(hollow)
		# what it throws on the page
		Slant.band(ci, Rect2(r.position + Vector2(-(r.size.y + 10.0) * Slant.LEAN * 0.5, r.size.y), Vector2(r.size.x, 10)), 0.0, 10.0, Color(0, 0, 0, 0.38 * high.a), Color(0, 0, 0, 0.0))
		Slant.band(ci, r, 0.0, r.size.y * 0.55, high, mid)
		Slant.band(ci, r, r.size.y * 0.55, r.size.y, mid, low)
		var p := Slant.shape(r)
		var rim := Color(light if power > 0.0 else high.lightened(0.2), 0.22 * high.a)
		for i in [1, 3]:                  # the sides: a hair of light, and no stairs
			RenderingServer.canvas_item_add_polyline(ci, PackedVector2Array([p[i], p[(i + 1) % 4]]), PackedColorArray([rim, rim]), 1.4, true)
		Slant.edges(ci, r, light, power)


## Lies on a button: a gleam over its face when a mouse comes to it, light running round its
## edges while it stays, a flare when it is pressed. Draws nothing, and costs nothing, else.
class Shine extends Control:
	var light := Slant.BLUE
	var _over := false
	var _t := 0.0
	var _flare := 0.0

	static func on(b: BaseButton, p_light := Slant.BLUE) -> Shine:
		var s := Shine.new()
		s.light = p_light
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.set_anchors_preset(Control.PRESET_FULL_RECT)
		s.set_process(false)
		b.add_child(s)
		b.mouse_entered.connect(func():
			if not UiKit.touch and not b.disabled:
				s._over = true
				s._t = 0.0
				s.set_process(true))
		b.mouse_exited.connect(func(): s._over = false)
		b.button_down.connect(func():
			s._flare = 1.0
			s.set_process(true))
		b.visibility_changed.connect(func():
			if not b.is_visible_in_tree():
				s._over = false)
		return s

	func _process(delta: float) -> void:
		_t += delta
		_flare = maxf(_flare - delta * 3.2, 0.0)
		if not _over and _flare == 0.0:
			set_process(false)
		queue_redraw()

	func _draw() -> void:
		var ci := get_canvas_item()
		var r := Rect2(Vector2.ZERO, size)
		if _flare > 0.0:
			Slant.edges(ci, r, light.lerp(Color.WHITE, 0.5), _flare * 1.6)
			Slant.band(ci, r, 0.0, size.y, Color(1, 1, 1, 0.20 * _flare), Color(1, 1, 1, 0.08 * _flare))
		if not _over:
			return
		var gleam := _t / 0.55
		if gleam < 1.0:
			var wide := clampf(size.x * 0.22, 30.0, 120.0)
			var x := lerpf(-wide, size.x + wide, gleam)
			_across(ci, r, x - wide, x, 0.0, 0.20)
			_across(ci, r, x, x + wide, 0.20, 0.0)
		var long := clampf(size.x * 0.4, 50.0, 200.0)
		var at := fposmod(_t * 0.9, 1.0) * (size.x + long)
		_run(ci, 0.0, at - long, at)
		_run(ci, size.y, size.x - at + long, size.x - at)

	## A strip from side to side, cut off at the edges of the button.
	func _across(ci: RID, r: Rect2, a: float, b: float, u: float, v: float) -> void:
		var from := clampf(a, 0.0, size.x)
		var to := clampf(b, 0.0, size.x)
		if to - from < 0.5:
			return
		var cu := Color(1, 1, 1, lerpf(u, v, (from - a) / (b - a)))
		var cv := Color(1, 1, 1, lerpf(u, v, (to - a) / (b - a)))
		var d := size.y * Slant.LEAN * 0.5
		RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([Vector2(from + d, 0), Vector2(to + d, 0), Vector2(to - d, size.y), Vector2(from - d, size.y)]),
			PackedColorArray([cu, cv, cv, cu]))

	func _run(ci: RID, y: float, tail: float, head: float) -> void:
		var d := (size.y * 0.5 - y) * Slant.LEAN
		var a := clampf(tail, 0.0, size.x)
		var b := clampf(head, 0.0, size.x)
		if absf(b - a) < 1.0:
			return
		var ca := Color(1, 1, 1, absf(a - tail) / absf(head - tail))
		var cb := Color(1, 1, 1, absf(b - tail) / absf(head - tail))
		RenderingServer.canvas_item_add_polyline(ci, PackedVector2Array([Vector2(a + d, y), Vector2(b + d, y)]), PackedColorArray([ca, cb]), 3.5, true)


## A column of leaning things: each row stands as far over as its height asks, so that the
## edges of all of them, and of the columns beside it, run in one line.
class Column extends VBoxContainer:
	func _init(gap := 12) -> void:
		add_theme_constant_override("separation", gap)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_SORT_CHILDREN:      # (the rows have just been laid out straight)
			for c in get_children():
				if c is Control:
					c.position.x += (size.y * 0.5 - c.position.y - c.size.y * 0.5) * Slant.LEAN
