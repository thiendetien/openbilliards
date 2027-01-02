# Copyright (c) 2026 Bida Sim fork authors.
#
# ui_kit.gd — the look of every panel and button, and small builders for them.
# The colours are the table's: slate, chalk, ivory and the yellow of the nine-ball,
# which is also the main button of a screen. What one presses leans (slant.gd).
class_name UiKit
extends RefCounted

const GOLD := Color("f5b81c")       # the nine-ball: main action, whose turn, records
const CHALK := Color("4fa3c7")      # what is selected
const IVORY := Color("f3efe3")      # text, score plates
const RED := Color("d8402f")        # fouls
const INK := Color("10191f")        # text on the bright ones
const PANEL := Color("15191c")      # slate
const RAISED := Color("272d32")     # a button lying on it
const LINE := Color("3c444a")
const WELL := Color("0b0e10")       # cut into it: tracks, text fields
const DIM := Color("b9c0c4")
const FINE := 7                    # stars from which a cue is shown in gold

const BODY: Font = preload("res://assets/fonts/Barlow-Medium.ttf")
const HEAD: Font = preload("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
const TITLE: Font = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")

# the same leaning, for the menu: a title (label() sets it in capitals) and what one presses
static var LOUD := _leaning(TITLE)
static var SAY := _leaning(HEAD)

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


static func _leaning(f: Font) -> Font:
	var v := FontVariation.new()
	v.base_font = f
	v.variation_transform = Transform2D(Vector2(1.0, 0.16), Vector2(0.0, 1.0), Vector2.ZERO)
	return v


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = BODY
	t.default_font_size = 20
	t.set_color("font_color", "Label", IVORY)

	var mist := func(a: float, pad := 16.0) -> Slant.Box: return Slant.Box.new(Color(1, 1, 1, a), Color(1, 1, 1, a * 0.7), pad)
	_button(t, "Button", mist.call(0.13), mist.call(0.26), Slant.Box.new(IVORY), IVORY, IVORY, INK)
	t.set_font("font", "Button", SAY)
	t.set_font_size("font_size", "Button", 23)
	t.set_stylebox("disabled", "Button", mist.call(0.05))
	t.set_color("font_disabled_color", "Button", Color(DIM, 0.6))

	_kind(t, "Primary", 27)
	_button(t, "Primary", Slant.Box.new(GOLD, GOLD.darkened(0.10), 22), Slant.Box.new(GOLD.lightened(0.25), GOLD, 22), Slant.Box.new(IVORY, IVORY, 22), INK, INK, INK)
	t.set_font("font", "Primary", LOUD)
	t.set_stylebox("disabled", "Primary", mist.call(0.07, 22.0))

	# the tabs over the pages of the menu, only words, and the one that is open
	var none := Color.TRANSPARENT
	for kind in ["Tab", "TabOn"]:
		_kind(t, kind, 30)
		t.set_font("font", kind, LOUD)
		var face := Slant.Box.new(none, none, 12)      # (the line under it: Motion.TabLine)
		_button(t, kind, face, face, face, IVORY if kind == "TabOn" else Color(IVORY, 0.72), IVORY, IVORY)
	# a key to type a number with
	_kind(t, "Key", 26)
	_button(t, "Key", mist.call(0.11), mist.call(0.22), Slant.Box.new(IVORY), IVORY, IVORY, INK)
	# a tile without a photograph, and the one of them that is chosen
	for kind in ["Card", "CardOn"]:
		_kind(t, kind, 21)
		var rim := IVORY if kind == "CardOn" else none
		_button(t, kind, Slant.Box.new(Slant.GLASS, Slant.GLASS_LOW).flat().framed(rim), mist.call(0.16).flat().framed(rim), mist.call(0.24).flat().framed(rim), IVORY, IVORY, IVORY)

	# an icon over the table (icon_button.gd)
	_kind(t, "Tool", 18)
	t.set_font("font", "Tool", HEAD)
	_button(t, "Tool", box(Color(PANEL, 0.80), 10), box(Color(PANEL, 0.80), 10), box(CHALK, 10), IVORY, IVORY, INK)
	t.set_stylebox("disabled", "Tool", box(Color(PANEL, 0.45), 10))

	# the same in a cell of a block (tool_block.gd), which has the plate
	_kind(t, "Cell", 16)
	t.set_font("font", "Cell", HEAD)
	_button(t, "Cell", box(Color.TRANSPARENT, 10), box(Color.TRANSPARENT, 10), box(CHALK, 10), IVORY, IVORY, INK)
	t.set_stylebox("disabled", "Cell", box(Color.TRANSPARENT, 10))

	# one line of a list
	_kind(t, "Row", 22)
	var line := box(Color.TRANSPARENT, 0)
	line.border_color = Color(1, 1, 1, 0.14)
	line.border_width_bottom = 1
	_button(t, "Row", line, box(Color(1, 1, 1, 0.10), 0), box(Color(1, 1, 1, 0.20), 0), IVORY, IVORY, IVORY)
	t.set_stylebox("disabled", "Row", line)

	# one of a few, side by side in a Track
	_kind(t, "Segment", 21)
	# (the same margins as the one that is on: a button does not grow when it is pressed, its text would be cut)
	var bare := box(Color.TRANSPARENT, 4, Color.TRANSPARENT, 16)
	_button(t, "Segment", bare, mist.call(0.12), Slant.Box.new(IVORY), DIM, IVORY, INK)
	t.set_stylebox("disabled", "Segment", bare)

	t.set_stylebox("panel", "PanelContainer", box(PANEL, 6, Color.TRANSPARENT, 36))
	t.set_type_variation("Track", "PanelContainer")
	t.set_stylebox("panel", "Track", Slant.Box.new(Color(0, 0, 0, 0.42), Color(0, 0, 0, 0.42), 0))

	for kind in ["HSlider", "VSlider"]:
		var groove := box(WELL, 4, Color.TRANSPARENT, 4)   # the margins are its thickness
		var done := box(GOLD if kind == "HSlider" else CHALK, 4, Color.TRANSPARENT, 4)
		for b: StyleBoxFlat in [groove, done]:
			b.content_margin_top = 4
			b.content_margin_bottom = 4
		t.set_stylebox("slider", kind, groove)
		t.set_stylebox("grabber_area", kind, done)
		t.set_stylebox("grabber_area_highlight", kind, done)
		t.set_icon("grabber", kind, _knob(IVORY))
		t.set_icon("grabber_highlight", kind, _knob(Color.WHITE))

	t.set_stylebox("normal", "LineEdit", Slant.Box.new(Color(0, 0, 0, 0.45)))
	t.set_stylebox("focus", "LineEdit", Slant.Box.new(Color.TRANSPARENT).lined(GOLD))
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
	if kind in ["", "Primary", "Key", "Card"]:
		var s := Slant.Shine.on(b, 0.0 if kind == "Card" else Slant.LEAN)
		if kind == "Primary":
			s.again()
	return b


## `n` of ten stars in a row, the first with its middle at `at`.
static func stars(on: CanvasItem, at: Vector2, n: int, r := 7.0) -> void:
	for i in 10:
		star(on, at + Vector2(i * r * 2.5, 0), r, GOLD if i < n else Color(IVORY, 0.14))


static func star(on: CanvasItem, at: Vector2, r: float, color: Color) -> void:
	var p := PackedVector2Array()
	for k in 10:
		p.append(at + Vector2.UP.rotated(TAU * k / 10.0) * (r if k % 2 == 0 else r * 0.45))
	on.draw_colored_polygon(p, color)


static func padlock(on: CanvasItem, at: Vector2, color := IVORY, k := 1.0) -> void:
	on.draw_arc(at + Vector2(0, -3) * k, 4.5 * k, PI, TAU, 14, color, 2.2 * k, true)
	on.draw_rect(Rect2(at + Vector2(-7, -3) * k, Vector2(14, 11) * k), color)


## A ring that goes round while something is on its way. `r`: its radius.
static func spinner(r := 20.0, color := GOLD) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(r, r) * 2.0
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.pivot_offset = Vector2(r, r)
	c.draw.connect(func():
		c.draw_arc(Vector2(r, r), r - 2.0, 0.0, TAU, 48, Color(color, 0.18), 4.0, true)
		c.draw_arc(Vector2(r, r), r - 2.0, 0.0, TAU * 0.3, 24, color, 4.0, true))
	c.ready.connect(func():
		var t := c.create_tween().set_loops()
		t.tween_property(c, "rotation", TAU, 0.9).from(0.0))
	return c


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
		l.uppercase = font == LOUD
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
