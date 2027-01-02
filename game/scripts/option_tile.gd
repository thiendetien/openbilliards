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
var _tall := false                # room for the balls over the words, not beside them
var balls := Rect2(0.3, 0.3, 0.4, 0.4)    # where they are in the picture, in shares of it: they stay clear of the words
const WORDS := 172.0              # how high the words are when the picture is over them
const BESIDE := 0.57              # where the picture begins when it is beside them, in shares of the width
var locked := Callable():         # tells for a value which pack it takes (packs.gd), "" for none
	set(f):
		locked = f
		_value.queue_redraw()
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
	var col := UiKit.vbox(5)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	if _picture:                                  # the words keep clear of it
		col.size_flags_stretch_ratio = 1.35
		var hold := Control.new()
		hold.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(hold)
		resized.connect(func():
			_tall = _picture_at(true).size.y * balls.size.y < size.y - WORDS
			hold.visible = not _tall
			col.alignment = BoxContainer.ALIGNMENT_END if _tall else BoxContainer.ALIGNMENT_CENTER
			queue_redraw())
	var head := UiKit.hbox(10)
	col.add_child(head)
	var name_ := UiKit.label(title, 30 if _picture else 21, UiKit.IVORY, UiKit.LOUD if _picture else UiKit.SAY)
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
	_value.draw.connect(func():
		if locked.is_valid() and locked.call(_options[_at()][0]) != "":
			UiKit.padlock(_value, Vector2(_value.size.x - 20.0, _value.size.y * 0.5 - 1.0), UiKit.GOLD))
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
		b.add_theme_stylebox_override(st, Slant.Box.new(Color(0, 0, 0, 0.45) if st == "normal" else Color(0, 0, 0, 0.25), Color(0, 0, 0, 0.45), 2))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, UiKit.IVORY)
	return b


func _arrow(way: int) -> Button:
	var b := _plain(func(): _step(way))
	b.custom_minimum_size.x = 56 if UiKit.touch else 48
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, Slant.Box.new(Color(1, 1, 1, 0.16 if st == "normal" else 0.32), Color(1, 1, 1, 0.12 if st == "normal" else 0.28), 8))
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


## What it is set to.
func value() -> Variant:
	return _options[_at()][0]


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
			_value.add_theme_stylebox_override(st, Slant.Box.new(c.lightened(0.08), c.darkened(0.12), 2))
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			_value.add_theme_color_override(k, UiKit.INK if c.get_luminance() > 0.42 else UiKit.IVORY)
	_dots.queue_redraw()
	_value.queue_redraw()


## A long name gets smaller letters rather than lose its end.
func _squeeze() -> void:
	var px := 24
	while px > 16 and UiKit.SAY.get_string_size(Lang.t(_value.text), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > _value.size.x - 10.0:
		px -= 1
	_value.add_theme_font_size_override("font_size", px)


func _draw_dots() -> void:
	for i in _options.size():
		var on := i == _at()
		_dots.draw_circle(Vector2(i * 13 + 6, 5), 4.0 if on else 3.0, UiKit.GOLD if on else Color(UiKit.IVORY, 0.30), true, -1, true)


## Where the picture goes, `over` the words or beside them: no smaller than its part of the
## tile, and the balls in the middle of what the words leave free.
func _picture_at(over: bool) -> Rect2:
	var from := 0.0 if over else size.x * BESIDE
	var to := size.x
	var t := _picture.get_size()
	var k := maxf((to - from) / t.x, 0.0 if over else size.y / t.y)
	if not over:                                  # few balls: closer
		k = maxf(k, minf(size.x * (1.0 - BESIDE) * 0.70 / (balls.size.x * t.x), size.y * 0.5 / (balls.size.y * t.y)))
	var s := t * k
	var free := Vector2(size.x * 0.5, (size.y - WORDS) * 0.5) if over else Vector2(size.x * (BESIDE + 1.05) * 0.5, size.y * 0.5)
	var p := free - balls.get_center() * s
	return Rect2(clampf(p.x, to - s.x, from), clampf(p.y, minf(size.y - s.y, 0.0), 0.0) if not over else minf(p.y, 0.0), s.x, s.y)


func _draw() -> void:
	var ci := get_canvas_item()
	var r := Rect2(Vector2.ZERO, size)
	Slant.shadow(ci, r)
	if not _picture:
		Slant.band(ci, r, 0.0, size.y, Slant.GLASS, Slant.GLASS_LOW)
		return
	var dark := Slant.SHADE.lightened(0.03)
	draw_rect(r, dark)
	var at := 0.0 if _tall else size.x * BESIDE
	var p := Slant.shape(Rect2(Vector2(at, 0), Vector2(size.x - at, size.y)))
	var pic := _picture_at(_tall)
	var uv := PackedVector2Array()
	for q in p:
		uv.append((q - pic.position) / pic.size)
	draw_colored_polygon(p, Color.WHITE, uv, _picture)
	if _tall:                                     # dark under the words, which are at the bottom
		Slant.band(ci, r, size.y - WORDS - 50.0, size.y - WORDS + 30.0, Color(dark, 0.0), dark)
		Slant.band(ci, r, size.y - WORDS + 30.0, size.y, dark, dark)
	else:                                         # it comes out of the dark beside them
		draw_polygon(Slant.shape(Rect2(at, 0, size.x * 0.12, size.y)), PackedColorArray([dark, Color(dark, 0.0), Color(dark, 0.0), dark]))
