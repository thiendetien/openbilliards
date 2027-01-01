# Copyright (c) 2026 Bida Sim fork authors.
#
# purse_view.gd — how coins look: the coin itself, how many there are, a bar that fills, a
# goal, and what a rack has brought in.
class_name PurseView
extends RefCounted


const COIN := preload("res://assets/still/coin.webp")


## A coin: the diamond of a rail on brass.
static func coin(on: CanvasItem, at: Vector2, r: float, dim := false) -> void:
	RenderingServer.canvas_item_set_default_texture_filter(on.get_canvas_item(), RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)
	on.draw_texture_rect(COIN, Rect2(at - Vector2(r, r) * 1.1, Vector2(r, r) * 2.2), false, Color(0.55, 0.55, 0.55) if dim else Color.WHITE)


## A number with a coin after it, its right end at `right`, on the line `y`.
static func price(on: CanvasItem, right: float, y: float, n: int, font_size := 18, dim := false) -> void:
	var r := font_size * 0.44
	coin(on, Vector2(right - r, y - font_size * 0.34), r, dim)
	on.draw_string(UiKit.HEAD, Vector2(right - 2.0 * r - 105.0, y), Wallet.number(n), HORIZONTAL_ALIGNMENT_RIGHT, 100.0, font_size, UiKit.DIM if dim else UiKit.IVORY)


## How far something has come.
static func bar(on: CanvasItem, r: Rect2, part: float, color := UiKit.GOLD) -> void:
	on.draw_rect(r, Color(1, 1, 1, 0.14))
	if part > 0.0:
		on.draw_rect(Rect2(r.position, Vector2(maxf(r.size.x * minf(part, 1.0), r.size.y), r.size.y)), color)


## The coins there are, for the head of a page.
class Chip extends Control:
	func _init() -> void:
		add_to_group("coins")
		custom_minimum_size = Vector2(110, 40)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		PurseView.coin(self, Vector2(14, size.y * 0.5), 12.0)
		draw_string(UiKit.HEAD, Vector2(33, size.y * 0.5 + 9.0), Wallet.number(Wallet.coins()), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, UiKit.IVORY)


## A goal, how far it has got and what it pays. `large`: on its own page.
class Goal extends Button:
	var _goal: Dictionary
	var _large: bool
	var _grown := 1.0                  # the bar fills when the page opens

	func _init(goal: Dictionary, act: Callable, large := false) -> void:
		_goal = goal
		_large = large
		custom_minimum_size.y = 96.0 if large else 58.0
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		focus_mode = Control.FOCUS_NONE
		theme_type_variation = "Card"
		if act.is_valid():
			pressed.connect(act)
			Slant.Shine.on(self, 0.0)
		else:
			mouse_filter = Control.MOUSE_FILTER_IGNORE
		if Motion.fresh:
			_grown = 0.0
			ready.connect(func(): create_tween().tween_method(func(u: float):
				_grown = u
				queue_redraw(), 0.0, 1.0, 0.9).set_delay(0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT))

	func _draw() -> void:
		var font := 26 if _large else 19
		var side := 26.0 if _large else 16.0
		var y := size.y * 0.5 + (0.0 if _large else -1.0)
		var tail := "%d / %d" % [roundi(_goal["have"] * _grown), _goal["goal"]]
		PurseView.price(self, size.x - side, y, _goal["coins"], font)
		var room := size.x - 2.0 * side - font * 3.0
		var px := font
		while px > 12 and UiKit.SAY.get_string_size(Goals.text(_goal), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
			px -= 1
		draw_string(UiKit.SAY, Vector2(side, y), Goals.text(_goal), HORIZONTAL_ALIGNMENT_LEFT, room, px, UiKit.IVORY)
		var low := size.y - (26.0 if _large else 17.0)
		var wide := 64.0 if _large else 48.0
		PurseView.bar(self, Rect2(side, low, size.x - 2.0 * side - wide, 5.0), _grown * _goal["have"] / _goal["goal"])
		draw_string(UiKit.HEAD, Vector2(size.x - side - wide, low + 9.0), tail, HORIZONTAL_ALIGNMENT_RIGHT, wide, 20 if _large else 15, UiKit.DIM)


## For the box after a rack; null when there is nothing to tell.
static func earned(e: Earnings) -> Control:
	var v := UiKit.vbox(4)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var say := func(text: String, size: int, color: Color, font: Font = null):
		var l := UiKit.label(text, size, color, font)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	if e.coins > 0:
		say.call(Lang.t("+%s xu") % Wallet.number(e.coins), 34, UiKit.GOLD, UiKit.HEAD)
		if e.lines.size() > 1:
			say.call(", ".join(e.lines.map(func(l): return "%s %d" % [l[0], l[1]])), 17, UiKit.DIM)
	if e.full:
		say.call(Lang.t("Hôm nay đã nhận đủ xu từ ván đấu, mục tiêu vẫn có thưởng"), 17, UiKit.DIM)
	for g in e.goals:
		say.call(Lang.t("Xong: %s, +%d xu") % g, 21, UiKit.IVORY, UiKit.HEAD)
	if e.band != "":
		say.call(Lang.t("Cơ %s: %s") % [CueParts.name_of(CueParts.chosen()), Lang.t(e.band).to_lower()], 21, UiKit.IVORY, UiKit.HEAD)
	if v.get_child_count() == 0:
		return null
	var id := Wallet.target()
	if id != "":
		var b := Control.new()
		b.custom_minimum_size = Vector2(380, 46)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var have := mini(Wallet.coins(), Wallet.price("cue", id))
		b.draw.connect(func():
			b.draw_string(UiKit.HEAD, Vector2(4, 24), CueParts.name_of(id), HORIZONTAL_ALIGNMENT_LEFT, 220, 20, UiKit.IVORY)
			b.draw_string(UiKit.HEAD, Vector2(196, 24), "%s / %s" % [Wallet.number(have), Wallet.number(Wallet.price("cue", id))], HORIZONTAL_ALIGNMENT_RIGHT, 180, 20, UiKit.IVORY)
			bar(b, Rect2(2, 33, 376, 9), float(have) / Wallet.price("cue", id)))
		v.add_child(b)
	return v
