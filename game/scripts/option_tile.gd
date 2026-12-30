# Copyright (c) 2026 Bida Sim fork authors.
#
# option_tile.gd — one thing to set before a game: its name, what it is now, an arrow either
# side to the next, a dot for each there is. Bound to a setting. It leans (slant.gd).
class_name OptionTile
extends PanelContainer

signal chosen

var _key := ""
var _options: Array               # [[value, text], ...]
var _value: Button
var _dots: Control
var _picture: Texture2D
var _tall := false                # room for the picture over the words, not beside them
var _paints := []                 # a colour for each option: the field is that


func _init(title: String, key: String, options: Array, about := "", picture := "") -> void:
	_key = key
	_options = options
	if picture != "":
		_picture = load(picture)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var paper := UiKit.box(Color.TRANSPARENT, 0)
	paper.content_margin_left = 14
	paper.content_margin_right = 14
	paper.content_margin_top = 8
	paper.content_margin_bottom = 8
	add_theme_stylebox_override("panel", paper)
	var row := UiKit.hbox(0)
	add_child(row)
	var col := Slant.Column.new(5)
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
	var name_ := UiKit.label(title, 26 if _picture else 21, UiKit.IVORY, UiKit.TITLE if _picture else UiKit.HEAD)
	name_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_.clip_text = true
	head.add_child(name_)
	_dots = Control.new()
	_dots.custom_minimum_size = Vector2(options.size() * 13, 10)
	_dots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dots.draw.connect(_draw_dots)
	head.add_child(_dots)
	var field := UiKit.hbox(4)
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
		var l := UiKit.label(about, 17, Color(UiKit.IVORY, 0.82))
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
	b.set_meta("sfx", "step")
	b.custom_minimum_size.y = 50 if UiKit.touch else 44
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, Slant.Box.new(UiKit.WELL if st == "normal" else UiKit.RAISED, UiKit.WELL, Slant.BLUE, 0.0, 2).even())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, UiKit.IVORY)
	return b


func _arrow(way: int) -> Button:
	var b := _plain(func(): _step(way))
	b.custom_minimum_size.x = 56 if UiKit.touch else 48
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, Slant.Box.new(Color("2f86ab"), Color("174f6a"), Slant.BLUE, 0.45 if st == "normal" else 1.0, 8))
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
			_value.add_theme_stylebox_override(st, Slant.Box.new(c.lightened(0.08), c.darkened(0.12), Slant.BLUE, 0.0, 2).even())
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			_value.add_theme_color_override(k, UiKit.INK if c.get_luminance() > 0.42 else UiKit.IVORY)
	_dots.queue_redraw()


## A long name gets smaller letters rather than lose its end.
func _squeeze() -> void:
	var px := 24
	while px > 16 and UiKit.HEAD.get_string_size(_value.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > _value.size.x - 10.0:
		px -= 1
	_value.add_theme_font_size_override("font_size", px)


func _draw_dots() -> void:
	for i in _options.size():
		var on := i == _at()
		_dots.draw_circle(Vector2(i * 13 + 6, 5), 4.0 if on else 3.0, Slant.BRIGHT if on else Color(UiKit.IVORY, 0.30), true, -1, true)


func _draw() -> void:
	var ci := get_canvas_item()
	var r := Rect2(Vector2.ZERO, size)
	var dark := Color("10222d")
	draw_style_box(Slant.Box.new(Color("234354"), dark, Slant.BLUE, 0.0).even(), r)
	if _picture:
		var at := 0.0 if _tall else size.x * 0.57
		var p := Slant.shape(Rect2(Vector2(at, 0), Vector2(size.x - at, size.y)))
		MenuTile.cover(self, _picture, p, Vector2(0.5, 0.42) if _tall else Vector2(0.56, 0.52))
		if _tall:                                 # dark under the words, which are at the bottom
			Slant.band(ci, r, size.y - 270.0, size.y - 165.0, Color(dark, 0.0), Color(dark, 0.94))
			Slant.band(ci, r, size.y - 165.0, size.y, Color(dark, 0.94), dark)
		else:                                     # it comes out of the dark beside them
			var d := size.y * Slant.LEAN * 0.5
			var x := at + size.x * 0.16
			draw_polygon(PackedVector2Array([Vector2(at + d, 0), Vector2(x + d, 0), Vector2(x - d, size.y), Vector2(at - d, size.y)]),
				PackedColorArray([Color("234354"), Color("23435400"), Color(dark, 0.0), dark]))
	Slant.edges(ci, r, Slant.BLUE, 0.62 if _picture else 0.30)
