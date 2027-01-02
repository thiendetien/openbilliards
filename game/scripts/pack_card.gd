# Copyright (c) 2027 Bida Sim fork authors.
#
# pack_card.gd — one of the two packs (packs.gd) on its page: a picture, what it costs, what is in it.
class_name PackCard
extends PanelContainer

const PICTURES := {"table": ["res://assets/menu/eight.webp", Vector2(0.55, 0.45)], "all": ["res://assets/menu/shop.webp", Vector2(0.45, 0.62)]}


## `first`: the one the page is about.
func _init(which: String, first: bool, store: Store) -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := Slant.Box.new(Slant.GLASS, Slant.GLASS_LOW, 0).flat()
	add_theme_stylebox_override("panel", box)
	var col := UiKit.vbox(0)
	add_child(col)
	var top := Control.new()
	top.custom_minimum_size.y = 84 if UiKit.phone() else 130
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top.clip_contents = true
	top.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var picture: Texture2D = load(PICTURES[which][0])
	var mine := Packs.bought(which)
	top.draw.connect(func():
		var r := Rect2(Vector2.ZERO, top.size)
		MenuTile.cover(top, picture, Slant.shape(r), PICTURES[which][1])
		Slant.foot(top.get_canvas_item(), r, 76.0)
		var cost := store.price(which)
		var px := 34
		var wide := UiKit.LOUD.get_string_size(cost, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x if not mine else 0.0
		var name_ := Packs.name_of(which).to_upper()
		var big := 40
		while big > 20 and UiKit.LOUD.get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > r.size.x - wide - 60.0:
			big -= 1
		top.draw_string(UiKit.LOUD, Vector2(20, r.size.y - 16.0), name_, HORIZONTAL_ALIGNMENT_LEFT, -1, big, UiKit.IVORY)
		if not mine:
			top.draw_string(UiKit.LOUD, Vector2(r.size.x - 20.0 - wide, r.size.y - 16.0), cost, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiKit.GOLD))
	top.resized.connect(top.queue_redraw)
	col.add_child(top)
	var pad := MarginContainer.new()
	for side in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, 20)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 14)
	col.add_child(pad)
	var list := UiKit.vbox(3 if UiKit.phone() else 8)
	pad.add_child(list)
	for t: String in Packs.GIVES[which]:
		var line := UiKit.hbox(12)
		list.add_child(line)
		var tick := Control.new()
		tick.custom_minimum_size = Vector2(18, 18)
		tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tick.draw.connect(func(): tick.draw_polyline(PackedVector2Array([Vector2(1, 9), Vector2(7, 15), Vector2(17, 3)]), UiKit.GOLD, 3.0, true))
		line.add_child(tick)
		var l := UiKit.label(t, 18 if UiKit.phone() else 21, UiKit.IVORY)
		l.clip_text = true
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(l)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	list.add_child(gap)
	var buy := UiKit.button("", store.buy.bind(which), 0, 56, "Primary")
	list.add_child(buy)
	var show_ := func():
		buy.text = Lang.t("Bạn đã có gói này" if mine else "Chưa mua được ở bản này" if not store.here() else "Mua")
		buy.disabled = mine or not store.can_buy(which)
		top.queue_redraw()
	show_.call()
	store.changed.connect(show_)
	tree_exiting.connect(func(): store.changed.disconnect(show_))
	if which == "all" and Packs.held == "table":
		list.add_child(UiKit.label("Bạn có gói Chủ bàn rồi nên chỉ trả phần chênh.", 17, UiKit.DIM))
	if first:                          # round all of it, the picture too
		var rim := Control.new()
		rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rim.draw.connect(func(): Slant.frame(rim.get_canvas_item(), Rect2(Vector2.ZERO, rim.size), UiKit.GOLD))
		add_child(rim)
