# Copyright (c) 2026 Bida Sim fork authors.
#
# slant.gd — how the menu is drawn: photographs and cards of dark glass stand straight and have
# no border, what one presses leans a little, and only what is chosen gets a frame. The face of
# a button or a card (a StyleBox, so any theme can use it) and the gleam over one.
class_name Slant
extends RefCounted

const LEAN := 0.0875               # of a button: across for one down (5 degrees off upright)
# a card over the picture behind the page, which goes on moving in it
const GLASS := Color(0.040, 0.050, 0.058, 0.70)
const GLASS_LOW := Color(0.020, 0.026, 0.031, 0.80)
static var _under: StyleBoxFlat
const SHADE := Color(0.014, 0.018, 0.022)    # under words that lie on a photograph


## The corners of a box that has `r` as its place, leaning or not.
static func shape(r: Rect2, lean := 0.0) -> PackedVector2Array:
	var d := r.size.y * lean * 0.5
	return PackedVector2Array([r.position + Vector2(d, 0), Vector2(r.end.x + d, r.position.y), r.end - Vector2(d, 0), Vector2(r.position.x - d, r.end.y)])


## A strip across `r` between two heights, from one colour to another.
static func band(ci: RID, r: Rect2, from: float, to: float, a: Color, b: Color) -> void:
	RenderingServer.canvas_item_add_polygon(ci, shape(Rect2(r.position.x, r.position.y + from, r.size.x, to - from)), PackedColorArray([a, a, b, b]))


## Dark at the foot of a photograph, for words `high` above its lower edge.
static func foot(ci: RID, r: Rect2, high: float) -> void:
	var top := maxf(r.size.y - high * 1.35 - 10.0, 0.0)
	var mid := maxf(r.size.y - high, top)
	band(ci, r, top, mid, Color(SHADE, 0.0), Color(SHADE, 0.34))
	band(ci, r, mid, r.size.y, Color(SHADE, 0.34), Color(SHADE, 0.80))


## The soft shadow a card throws on the page, all round it: it stands before the picture.
static func shadow(ci: RID, r: Rect2) -> void:
	if _under == null:
		_under = StyleBoxFlat.new()
		_under.draw_center = false
		_under.shadow_color = Color(0, 0, 0, 0.24)
		_under.shadow_size = 12
	_under.draw(ci, r)


## Round what is chosen.
static func frame(ci: RID, r: Rect2, c: Color, wide := 3.0, lean := 0.0) -> void:
	var p := shape(r.grow(-wide * 0.5), lean)
	p.append(p[0])
	p.append(p[1])                       # (so that the first corner is closed as well)
	RenderingServer.canvas_item_add_polyline(ci, p, PackedColorArray([c]), wide, lean != 0.0)


## The face of a button (it leans) or of a card (`flat`).
class Box extends StyleBox:
	var high: Color
	var low: Color
	var lean := Slant.LEAN
	var rim := Color.TRANSPARENT       # a frame round it
	var under := Color.TRANSPARENT     # a line along its foot

	func _init(p_high: Color, p_low := p_high, pad := 16.0) -> void:
		high = p_high
		low = p_low
		content_margin_left = pad
		content_margin_right = pad
		content_margin_top = pad * 0.4
		content_margin_bottom = pad * 0.4

	func flat() -> Box:
		lean = 0.0
		return self

	func framed(c: Color) -> Box:
		rim = c
		return self

	func lined(c: Color) -> Box:
		under = c
		return self

	func _draw(ci: RID, r: Rect2) -> void:
		var p := Slant.shape(r, lean)
		if high.a > 0.0:
			RenderingServer.canvas_item_add_polygon(ci, p, PackedColorArray([high, high, low, low]))
			if lean != 0.0:                # no stairs on the sides
				for i in [1, 3]:
					RenderingServer.canvas_item_add_polyline(ci, PackedVector2Array([p[i], p[(i + 1) % 4]]), PackedColorArray([Color(high, high.a * 0.5)]), 1.0, true)
		if under.a > 0.0:
			RenderingServer.canvas_item_add_rect(ci, Rect2(r.position.x + content_margin_left, r.end.y - 4.0, r.size.x - content_margin_left - content_margin_right, 4.0), under)
		if rim.a > 0.0:
			Slant.frame(ci, r, rim, 3.0, lean)


## Lies on a button: a gleam over its face when a mouse comes to it, a flash when it is
## pressed (and it gives way: Motion.press). Draws nothing, and costs nothing, else.
class Shine extends Control:
	var lean := Slant.LEAN
	var _t := 1.0
	var _flash := 0.0

	static func on(b: BaseButton, p_lean := Slant.LEAN) -> Shine:
		var s := Shine.new()
		s.lean = p_lean
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.set_anchors_preset(Control.PRESET_FULL_RECT)
		s.set_process(false)
		b.add_child(s)
		Motion.press(b)
		b.mouse_entered.connect(func():
			if not UiKit.touch and not b.disabled:
				s._t = 0.0
				s.set_process(true))
		b.button_down.connect(func():
			s._flash = 1.0
			s.set_process(true))
		return s

	## Gleams by itself every few seconds: the one button a page of the menu is about. Not at
	## the table, where nothing may draw the eye.
	func again() -> void:
		if Motion.still():
			return
		ready.connect(func():
			var up := get_parent()
			while up and not up is MenuGround:
				up = up.get_parent()
			if up == null:
				return
			var t := create_tween().set_loops()
			t.tween_interval(4.5)
			t.tween_callback(func():
				_t = 0.0
				set_process(true)))

	func _process(delta: float) -> void:
		_t = minf(_t + delta / 0.55, 1.0)
		_flash = maxf(_flash - delta * 3.6, 0.0)
		if _t >= 1.0 and _flash == 0.0:
			set_process(false)
		queue_redraw()

	func _draw() -> void:
		if _flash > 0.0:
			draw_colored_polygon(Slant.shape(Rect2(Vector2.ZERO, size), lean), Color(1, 1, 1, 0.26 * _flash))
		if _t < 1.0:
			var wide := clampf(size.x * 0.22, 30.0, 120.0)
			var x := lerpf(-wide, size.x + wide, _t)
			_across(x - wide, x, 0.0, 0.16)
			_across(x, x + wide, 0.16, 0.0)

	## A strip from side to side, cut off at the edges of the button.
	func _across(a: float, b: float, u: float, v: float) -> void:
		var from := clampf(a, 0.0, size.x)
		var to := clampf(b, 0.0, size.x)
		if to - from < 0.5:
			return
		var cu := Color(1, 1, 1, lerpf(u, v, (from - a) / (b - a)))
		var cv := Color(1, 1, 1, lerpf(u, v, (to - a) / (b - a)))
		draw_polygon(Slant.shape(Rect2(from, 0, to - from, size.y), lean), PackedColorArray([cu, cv, cv, cu]))
