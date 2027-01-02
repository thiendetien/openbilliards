# Copyright (c) 2026 Bida Sim fork authors.
#
# purse_view.gd — how coins look: the coin itself, how many there are, and what a rack has
# brought in.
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
		say.call(Lang.t("Hôm nay đã nhận đủ %d xu, mai đánh lại có xu tiếp") % Wallet.A_DAY, 17, UiKit.DIM)
	if e.band != "":
		say.call(Lang.t("Cơ %s: %s") % [CueParts.name_of(CueParts.chosen()), Lang.t(e.band).to_lower()], 21, UiKit.IVORY, UiKit.HEAD)
	return v if v.get_child_count() > 0 else null
