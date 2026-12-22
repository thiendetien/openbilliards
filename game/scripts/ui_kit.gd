# Copyright (c) 2026 Bida Sim fork authors.
#
# ui_kit.gd — the look of every panel and button, and small builders for them.
class_name UiKit
extends RefCounted

const GOLD := Color(0.93, 0.74, 0.32)
const PANEL := Color(0.055, 0.06, 0.07, 0.93)
const DIM := Color(1, 1, 1, 0.62)

static var _theme: Theme


static func box(color: Color, radius := 10, border := Color.TRANSPARENT, pad := 14) -> StyleBoxFlat:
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


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font_size = 20
	for c in ["Button", "OptionButton"]:
		t.set_stylebox("normal", c, box(Color(1, 1, 1, 0.075), 10))
		t.set_stylebox("hover", c, box(Color(1, 1, 1, 0.15), 10))
		t.set_stylebox("pressed", c, box(Color(GOLD, 0.30), 10, GOLD))
		t.set_stylebox("hover_pressed", c, box(Color(GOLD, 0.36), 10, GOLD))
		t.set_stylebox("disabled", c, box(Color(1, 1, 1, 0.03), 10))
		t.set_stylebox("focus", c, StyleBoxEmpty.new())
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 16, Color(1, 1, 1, 0.08), 28))
	_theme = t
	return t


static func button(text: String, cb: Callable, w := 0, h := 58) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.focus_mode = Control.FOCUS_NONE
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


## The one button a screen is about.
static func primary(text: String, cb: Callable, w := 0) -> Button:
	var b := button(text, cb, w, 62)
	b.add_theme_stylebox_override("normal", box(GOLD, 10))
	b.add_theme_stylebox_override("hover", box(GOLD.lightened(0.15), 10))
	b.add_theme_stylebox_override("pressed", box(GOLD.darkened(0.2), 10))
	for s in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(s, Color(0.09, 0.07, 0.03))
	return b


static func label(text: String, size := 20, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func vbox(gap := 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	return v


static func hbox(gap := 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	return h
