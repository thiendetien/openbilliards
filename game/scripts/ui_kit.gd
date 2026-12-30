# Copyright (c) 2026 Bida Sim fork authors.
#
# ui_kit.gd — the look of every panel and button, and small builders for them.
# The colours are the table's: slate, chalk, ivory and the yellow of the nine-ball,
# which is also what the main button of a screen is made of. What one presses leans (slant.gd).
class_name UiKit
extends RefCounted

const GOLD := Color("f5b81c")       # the nine-ball: main action, whose turn, records
const CHALK := Color("4fa3c7")      # what is selected
const IVORY := Color("f3efe3")      # text, score plates
const RED := Color("d8402f")        # fouls
const INK := Color("10191f")        # text on the bright ones
const PANEL := Color("14232e")      # slate
const RAISED := Color("1f3543")     # a button lying on it
const LINE := Color("30495a")
const WELL := Color("0c161d")       # cut into it: tracks, text fields
const DIM := Color("9fb3bf")

const BODY: Font = preload("res://assets/fonts/Barlow-Medium.ttf")
const HEAD: Font = preload("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
const TITLE: Font = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")

static var _theme: Theme
static var touch := false        # fingers: nothing to press is under 56 high (45 pt on an iPad)
const PHONE := 1.15
static var zoom := 1.0          # a phone: everything this much bigger than on a tablet or a PC
static var fake_inset := Vector2.ZERO   # to look at a notch on a PC


## The nine-ball laid flat: ivory above and below a yellow band.
class NineBall extends StyleBox:
	var band := GOLD

	func _init(p_band := GOLD) -> void:
		band = p_band
		content_margin_left = 22
		content_margin_right = 22
		content_margin_top = 6
		content_margin_bottom = 6

	func _draw(ci: RID, rect: Rect2) -> void:
		UiKit.box(IVORY, 5).draw(ci, rect)
		RenderingServer.canvas_item_add_rect(ci, Rect2(rect.position + Vector2(0, 7), rect.size - Vector2(0, 14)), band)


## The edge of a sheet: a table rail with its sights.
class Rail extends Control:
	func _init() -> void:
		custom_minimum_size.x = 18
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), WELL)
		draw_rect(Rect2(0, 0, 2, size.y), LINE)
		for i in 7:
			var c := Vector2(size.x * 0.5 + 1, size.y * (i + 1) / 8.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(3.5, 0), c + Vector2(0, 7), c + Vector2(-3.5, 0)]), IVORY)


static func box(color: Color, radius := 4, border := Color.TRANSPARENT, pad := 14) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	if border.a > 0.0:
		b.border_color = border
		b.set_border_width_all(2)
	b.content_margin_left = pad
	b.content_margin_right = pad
	b.content_margin_top = pad * 0.5
	b.content_margin_bottom = pad * 0.5
	return b


## A small panel over the table.
static func plate(pad := 16) -> StyleBoxFlat:
	return box(Color(PANEL, 0.94), 6, Color.TRANSPARENT, pad)


## Space to leave at the sides and at the bottom for a notch and the home bar, in
## canvas units. Both sides alike: the phone can be held either way round.
static func safe_inset() -> Vector2:
	if fake_inset != Vector2.ZERO or not OS.has_feature("mobile"):
		return fake_inset / zoom
	var screen := Vector2(DisplayServer.screen_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if screen.y <= 0.0 or not safe.has_area():
		return Vector2.ZERO
	var unit := maxf(720.0 / screen.y, 1280.0 / screen.x)      # stretch: canvas_items, expand
	return Vector2(maxf(safe.position.x, screen.x - safe.end.x), maxf(screen.y - safe.end.y, 0.0)) * unit / zoom


## A phone is half as high as a tablet and held as far away: draw everything bigger on it,
## but no more than it takes to read and to hit: whatever is drawn hides table.
static func fit_phone(window: Window, screen: Vector2) -> void:
	var shape := maxf(screen.x, screen.y) / maxf(minf(screen.x, screen.y), 1.0)
	zoom = clampf(720.0 * shape / 1150.0, 1.0, PHONE) if shape > 1.7 else 1.0
	window.content_scale_factor = zoom


static func phone() -> bool:
	return zoom > 1.0


## × the way of a finger that aims: the feel on a phone was set when everything there was
## drawn 1.35 times as large, and stays that whatever the scale.
static func finger() -> float:
	return zoom / 1.35 if phone() else 1.0


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = BODY
	t.default_font_size = 20
	t.set_color("font_color", "Label", IVORY)

	_button(t, "Button", Slant.Box.new(Color("284b5e"), Color("12293a")), Slant.Box.new(Color("356481"), Color("1a3d54"), Slant.BLUE, 1.0),
		Slant.Box.new(Color("4aa0c6"), Color("256a8c"), Slant.BRIGHT, 1.0), IVORY, IVORY, IVORY)
	t.set_font("font", "Button", HEAD)
	t.set_font_size("font_size", "Button", 23)
	t.set_stylebox("disabled", "Button", Slant.Box.new(Color(RAISED, 0.45), Color(RAISED, 0.30), Slant.BLUE, 0.12))
	t.set_color("font_disabled_color", "Button", Color(DIM, 0.6))

	_kind(t, "Primary", 26)
	var sun := func(high: String, low: String, power: float) -> StyleBox:
		var b := Slant.Box.new(Color(high), Color(low), Slant.SUN, power, 22)
		b.hollow = 0.0
		return b
	_button(t, "Primary", sun.call("ffd566", "e39c0a", 0.7), sun.call("ffe28e", "f2ad1c", 1.0), sun.call("fff0bd", "ffc93e", 1.0), INK, INK, INK)
	t.set_font("font", "Primary", TITLE)
	t.set_stylebox("disabled", "Primary", Slant.Box.new(Color(RAISED, 0.45), Color(RAISED, 0.30), Slant.BLUE, 0.12, 22))

	# the tabs over the pages of the menu, and the one that is open
	_kind(t, "Tab", 25)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		t.set_stylebox(st, "Tab", t.get_stylebox(st, "Button"))
	_kind(t, "TabOn", 25)
	var on := Slant.Box.new(Color("4aa7cd"), Color("1f6385"), Slant.BRIGHT, 1.0)
	on.hollow = 0.15
	_button(t, "TabOn", on, on, on, IVORY, IVORY, IVORY)
	# a key to type a number with
	_kind(t, "Key", 26)
	_button(t, "Key", Slant.Box.new(Color("30576c"), Color("1a3747"), Slant.BLUE, 0.25), Slant.Box.new(Color("3f7089"), Color("23495d"), Slant.BLUE, 0.8), on, IVORY, IVORY, IVORY)

	# an icon over the table (icon_button.gd)
	_kind(t, "Tool", 18)
	_button(t, "Tool", box(Color(PANEL, 0.80), 10), box(Color(PANEL, 0.80), 10), box(CHALK, 10), IVORY, IVORY, INK)
	t.set_stylebox("disabled", "Tool", box(Color(PANEL, 0.45), 10))

	# the same in a cell of a block (tool_block.gd), which has the plate
	_kind(t, "Cell", 16)
	_button(t, "Cell", box(Color.TRANSPARENT, 10), box(Color.TRANSPARENT, 10), box(CHALK, 10), IVORY, IVORY, INK)
	t.set_stylebox("disabled", "Cell", box(Color.TRANSPARENT, 10))

	# one line of a list
	_kind(t, "Row", 22)
	var line := box(Color.TRANSPARENT, 0)
	line.border_color = LINE
	line.border_width_bottom = 1
	_button(t, "Row", line, box(RAISED), box(LINE), IVORY, IVORY, IVORY)
	t.set_stylebox("disabled", "Row", line)

	# one of a few, side by side in a Track
	_kind(t, "Segment", 21)
	# (the same margins as the one that is on: a button does not grow when it is pressed, its text would be cut)
	var bare := box(Color.TRANSPARENT, 4, Color.TRANSPARENT, 16)
	_button(t, "Segment", bare, Slant.Box.new(RAISED, RAISED, Slant.BLUE, 0.0).even(), on, DIM, IVORY, IVORY)
	t.set_stylebox("disabled", "Segment", bare)

	t.set_stylebox("panel", "PanelContainer", box(PANEL, 6, Color.TRANSPARENT, 36))
	t.set_type_variation("Track", "PanelContainer")
	t.set_stylebox("panel", "Track", Slant.Box.new(WELL, WELL, Slant.BLUE, 0.0, 0).even())

	for kind in ["HSlider", "VSlider"]:
		var groove := box(WELL, 4, Color.TRANSPARENT, 4)   # the margins are its thickness
		var done := box(CHALK, 4, Color.TRANSPARENT, 4)
		for b: StyleBoxFlat in [groove, done]:
			b.content_margin_top = 4
			b.content_margin_bottom = 4
		t.set_stylebox("slider", kind, groove)
		t.set_stylebox("grabber_area", kind, done)
		t.set_stylebox("grabber_area_highlight", kind, done)
		t.set_icon("grabber", kind, _knob(IVORY))
		t.set_icon("grabber_highlight", kind, _knob(Color.WHITE))

	t.set_stylebox("normal", "LineEdit", Slant.Box.new(WELL, WELL, Slant.BLUE, 0.0).even())
	t.set_stylebox("focus", "LineEdit", Slant.Box.new(Color.TRANSPARENT, Color.TRANSPARENT, Slant.BRIGHT, 0.8))
	t.set_color("font_color", "LineEdit", IVORY)
	t.set_color("caret_color", "LineEdit", GOLD)
	_theme = t
	return t


static func _kind(t: Theme, name: String, font_size: int) -> void:
	t.set_type_variation(name, "Button")
	t.set_font_size("font_size", name, font_size)


static func _button(t: Theme, kind: String, up: StyleBox, over: StyleBox, down: StyleBox, c_up: Color, c_over: Color, c_down: Color) -> void:
	t.set_stylebox("normal", kind, up)
	t.set_stylebox("hover", kind, over)
	t.set_stylebox("pressed", kind, down)
	t.set_stylebox("hover_pressed", kind, down)
	t.set_stylebox("focus", kind, StyleBoxEmpty.new())
	t.set_color("font_color", kind, c_up)
	t.set_color("font_focus_color", kind, c_up)
	t.set_color("font_hover_color", kind, c_over)
	t.set_color("font_pressed_color", kind, c_down)
	t.set_color("font_hover_pressed_color", kind, c_down)


## A ball for the sliders.
static func _knob(color: Color) -> ImageTexture:
	const D := 26
	var img := Image.create(D, D, false, Image.FORMAT_RGBA8)
	for y in D:
		for x in D:
			var p := Vector2(x + 0.5, y + 0.5) - Vector2.ONE * D * 0.5
			var low := clampf((p.x + p.y) / D, 0.0, 1.0) * 0.35
			img.set_pixel(x, y, Color(color.darkened(low), clampf(D * 0.5 - p.length(), 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


static func button(text: String, cb: Callable, w := 0, h := 52, kind := "") -> Button:
	var b := Button.new()
	if touch:
		h = maxi(h, 56)
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.focus_mode = Control.FOCUS_NONE
	b.theme_type_variation = kind
	if cb.is_valid():
		b.pressed.connect(cb)
	if kind in ["", "Primary", "Tab", "TabOn", "Key"]:
		Slant.Shine.on(b, Slant.SUN if kind == "Primary" else Slant.BLUE)
	return b


## `n` of ten stars in a row, the first with its middle at `at`.
static func stars(on: CanvasItem, at: Vector2, n: int, r := 7.0) -> void:
	for i in 10:
		var p := PackedVector2Array()
		for k in 10:
			p.append(at + Vector2(i * r * 2.5, 0) + Vector2.UP.rotated(TAU * k / 10.0) * (r if k % 2 == 0 else r * 0.45))
		on.draw_colored_polygon(p, GOLD if i < n else Color(IVORY, 0.14))


## The one button a screen is about.
static func primary(text: String, cb: Callable, w := 0) -> Button:
	return button(text, cb, w, 62, "Primary")


static func label(text: String, size := 20, color := IVORY, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font:
		l.add_theme_font_override("font", font)
	return l


## A few buttons of which one is on. `options` = [[value, text], ...]; returns them
## by value. `track` is what goes on the screen.
static func segments(track: PanelContainer, options: Array, now: Variant, pick: Callable, w := 76, h := 44) -> Dictionary:
	track.theme_type_variation = "Track"
	track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row := hbox(2)
	track.add_child(row)
	var group := ButtonGroup.new()
	var out := {}
	for o in options:
		var b := button(o[1], pick.bind(o[0]), w, h, "Segment")
		b.toggle_mode = true
		b.button_group = group
		b.set_pressed_no_signal(now == o[0])
		row.add_child(b)
		out[o[0]] = b
	return out


static func vbox(gap := 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	return v


static func hbox(gap := 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	return h
