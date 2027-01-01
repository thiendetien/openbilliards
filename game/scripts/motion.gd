# Copyright (c) 2027 Bida Sim fork authors.
#
# motion.gd — how the menu moves: what is on a page comes in one thing after another, the line
# under the tabs slides to the next one, a button gives way under the finger, and now and then
# a light passes over the tiles. Short and gentle, and nothing of it where the device asks for
# things to keep still. The containers keep their places: only what is drawn moves.
class_name Motion
extends RefCounted

const STEP := 0.035                # [s] from one thing to the next
const WAVE := 8.0                  # [s] from one light over the tiles to the next

static var fresh := true           # the page being built is another one, not the same drawn anew
static var _page := ""


static func still() -> bool:
	return DisplayServer.accessibility_should_reduce_animation() == 1


## A page is about to be built; `page` tells it from the others.
static func turn(page: String) -> void:
	fresh = page != _page and not still()
	_page = page


## Comes in from `by` away.
static func enter(c: Control, wait := 0.0, by := Vector2(44, 0)) -> void:
	var a := c.modulate.a
	c.offset_transform_enabled = true
	c.offset_transform_position = by
	c.modulate.a = 0.0
	var t := c.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "offset_transform_position", Vector2.ZERO, 0.38).set_delay(wait)
	t.tween_property(c, "modulate:a", a, 0.26).set_delay(wait)


## Everything in `box` comes in, one after another (not the tiles that do so themselves).
static func enter_all(box: Control, skip: Control = null) -> void:
	var all: Array[Control] = []
	_gather(box, skip, all, 0)
	for i in all.size():
		enter(all[i], minf(i * STEP, 0.4))


static func _gather(box: Control, skip: Control, all: Array[Control], deep: int) -> void:
	for c in box.get_children():
		if c == skip or not c is Control or not c.visible or (c is MenuTile and c.arrives):
			continue
		if c is BoxContainer and deep < 3 and c.get_child_count() > 1:
			_gather(c, skip, all, deep + 1)
		else:
			all.append(c)


## Gives way while it is pressed, and springs back.
static func press(b: BaseButton) -> void:
	if still():
		return
	var go := func(to: float, time: float, how: Tween.TransitionType):
		b.offset_transform_enabled = true
		b.create_tween().tween_property(b, "offset_transform_scale", Vector2(to, to), time).set_trans(how).set_ease(Tween.EASE_OUT)
	b.button_down.connect(func(): go.call(1.0 - clampf(9.0 / maxf(b.size.x, 1.0), 0.008, 0.06), 0.07, Tween.TRANS_QUAD))
	b.button_up.connect(func(): go.call(1.0, 0.28, Tween.TRANS_BACK))


## The light that now and then passes over the whole page, as much of it as falls on `c`;
## `t` [s] since the page opened.
static func wave(c: Control, t: float) -> void:
	var f := fmod(t + WAVE - 2.5, WAVE) / 1.7
	if f > 1.0:
		return
	var page := c.get_viewport_rect().size
	var wide := page.x * 0.13
	const TILT := 0.35
	var at := lerpf(-wide, page.x + page.y * TILT + wide, f) - c.global_position.x - c.global_position.y * TILT
	var whole := PackedVector2Array([Vector2.ZERO, Vector2(c.size.x, 0), c.size, Vector2(0, c.size.y)])
	var down := c.size.y * TILT
	for side in [-1.0, 1.0]:
		var a := at + minf(side * wide, 0.0)
		var b := at + maxf(side * wide, 0.0)
		for p in Geometry2D.intersect_polygons(whole, PackedVector2Array([Vector2(a, 0), Vector2(b, 0), Vector2(b - down, c.size.y), Vector2(a - down, c.size.y)])):
			var colors := PackedColorArray()
			for q in p:
				colors.append(Color(1, 1, 1, 0.13 * clampf(1.0 - absf(q.x + q.y * TILT - at) / wide, 0.0, 1.0)))
			if Geometry2D.triangulate_polygon(p).size() > 0:
				c.draw_polygon(p, colors)


## The gold line under the tab one is on: comes over from the tab one was on.
class TabLine extends Control:
	static var _last := Vector2.ZERO   # where it was: from, to, across the screen
	var _from := Vector2.ZERO
	var _go := -1.0

	static func forget() -> void:
		_last = Vector2.ZERO

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var x := global_position.x
		var to := Vector2(12.0, size.x - 12.0)
		if _go < 0.0:                      # (only now does it know its place)
			_from = _last - Vector2(x, x) if _last != Vector2.ZERO else Vector2(size.x, size.x) * 0.5
			_go = 0.0 if not Motion.still() else 1.0
			if _go < 1.0:
				create_tween().tween_method(func(u: float):
					_go = u
					queue_redraw(), 0.0, 1.0, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_last = to + Vector2(x, x)
		var now := _from.lerp(to, _go)
		draw_rect(Rect2(now.x, size.y - 4.0, now.y - now.x, 4.0), UiKit.GOLD)
