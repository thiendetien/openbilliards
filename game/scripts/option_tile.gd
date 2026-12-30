# Copyright (c) 2026 Bida Sim fork authors.
#
# option_tile.gd — one thing to set before a game: its name, what it is now, an arrow either
# side to the next, a dot for each there is. Bound to a setting.
class_name OptionTile
extends PanelContainer

signal chosen

var _key := ""
var _options: Array               # [[value, text], ...]
var _value: Button
var _dots: Control
var _picture: Texture2D
var _tall := false                # room for the picture over the words, not beside them
var _dark := false
var _paints := []                 # a colour for each option: the field is that


func _init(title: String, key: String, options: Array, about := "", picture := "", dark := false) -> void:
	_key = key
	_options = options
	_dark = dark
	if picture != "":
		_picture = load(picture)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var paper := UiKit.box(Color.TRANSPARENT, 0)
	paper.content_margin_left = 16
	paper.content_margin_right = 16
	paper.content_margin_top = 8
	paper.content_margin_bottom = 8
	add_theme_stylebox_override("panel", paper)
	var row := UiKit.hbox(0)
	add_child(row)
	var col := UiKit.vbox(4)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	if _picture:                                  # the words keep clear of it
		col.size_flags_stretch_ratio = 1.35
		var hold := Control.new()
		hold.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(hold)
		resized.connect(func():
			_tall = size.y > 330.0
			hold.visible = not _tall
			col.alignment = BoxContainer.ALIGNMENT_END if _tall else BoxContainer.ALIGNMENT_CENTER
			queue_redraw())
	var head := UiKit.hbox(10)
	col.add_child(head)
	var name_ := UiKit.label(title, 26 if _picture else 21, UiKit.IVORY if dark else UiKit.INK, UiKit.TITLE if _picture else UiKit.HEAD)
	name_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_.clip_text = true
	head.add_child(name_)
	_dots = Control.new()
	_dots.custom_minimum_size = Vector2(options.size() * 13, 10)
	_dots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dots.draw.connect(_draw_dots)
	head.add_child(_dots)
	var field := UiKit.hbox(0)
	col.add_child(field)
	field.add_child(_arrow(-1))
	_value = _plain(func(): _step(1))
	_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_value.clip_text = true
	_value.add_theme_font_size_override("font_size", 24)
	field.add_child(_value)
	field.add_child(_arrow(1))
	_value.resized.connect(_squeeze)
	if about != "":
		var l := UiKit.label(about, 17, Color(UiKit.INK, 0.78))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_constant_override("line_spacing", -2)
		l.clip_text = true                        # (else it asks for a line a word until it has its width)
		l.custom_minimum_size.y = 62
		col.add_child(l)
	_show()


## Shows the colour itself behind its name.
func paint(colors: Array) -> void:
	_paints = colors
	_show()


func _plain(act: Callable) -> Button:
	var b := UiKit.button("", act, 0, 44)
	b.custom_minimum_size.y = 50 if UiKit.touch else 44
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, UiKit.box(UiKit.WELL if st == "normal" else UiKit.RAISED, 0, Color.TRANSPARENT, 8))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, UiKit.IVORY)
	return b


func _arrow(way: int) -> Button:
	var b := _plain(func(): _step(way))
	b.custom_minimum_size.x = 56 if UiKit.touch else 48
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, UiKit.box({"normal": Color("2b7fa6"), "hover": UiKit.CHALK}.get(st, UiKit.LINE), 0))
	b.draw.connect(func():
		var c := b.size * 0.5
		b.draw_colored_polygon(PackedVector2Array([c + Vector2(-5 * way, -9), c + Vector2(7 * way, 0), c + Vector2(-5 * way, 9)]), UiKit.IVORY))
	return b


func _at() -> int:
	var now: Variant = GameSettings.read(_key)
	for i in _options.size():
		if _options[i][0] == now:
			return i
	return 0


func _step(way: int) -> void:
	GameSettings.write(_key, _options[posmod(_at() + way, _options.size())][0])
	_show()
	chosen.emit()


func _show() -> void:
	_value.text = _options[_at()][1]
	if _value.size.x > 40.0:
		_squeeze()
	if not _paints.is_empty():
		var c: Color = _paints[_at()]
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			_value.add_theme_stylebox_override(st, UiKit.box(c, 0, Color.TRANSPARENT, 8))
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			_value.add_theme_color_override(k, UiKit.INK if c.get_luminance() > 0.42 else UiKit.IVORY)
	_dots.queue_redraw()


## A long name gets smaller letters rather than lose its end.
func _squeeze() -> void:
	var px := 24
	while px > 16 and UiKit.HEAD.get_string_size(_value.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > _value.size.x - 18.0:
		px -= 1
	_value.add_theme_font_size_override("font_size", px)


func _draw_dots() -> void:
	for i in _options.size():
		var on := i == _at()
		_dots.draw_circle(Vector2(i * 13 + 6, 5), 4.0 if on else 3.0, Color("2b7fa6") if on and not _dark else (UiKit.CHALK if on else Color(UiKit.IVORY if _dark else UiKit.INK, 0.28)), true, -1, true)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiKit.RAISED if _dark else UiKit.IVORY)
	if _picture and _tall:
		var low := size.y - 178.0
		var high := low - size.x * 0.10
		MenuTile.cover(self, _picture, PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, high), Vector2(0, low)]), Vector2(0.5, 0.55))
		draw_line(Vector2(0, low), Vector2(size.x, high), UiKit.CHALK, 4.0, true)
	elif _picture:
		var lean := size.y * MenuTile.LEAN
		var x := size.x * 0.60 - lean * 0.2
		MenuTile.cover(self, _picture, PackedVector2Array([Vector2(x + lean, 0), Vector2(size.x, 0), size, Vector2(x, size.y)]), Vector2(0.56, 0.52))
		draw_line(Vector2(x + lean, 0), Vector2(x, size.y), UiKit.CHALK, 4.0, true)
