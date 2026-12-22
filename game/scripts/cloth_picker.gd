# Copyright (c) 2026 Bida Sim fork authors.
#
# cloth_picker.gd — the cloth colours on offer, and the swatch panel that picks
# one. The choice is remembered (GameSettings).
class_name ClothPicker
extends PanelContainer

signal picked(index: int)

# id (saved), name shown, albedo. Dark charcoal first: the default.
const COLORS := [
	["charcoal", "Đen than", Color(0.125, 0.128, 0.135)],
	["slate", "Xám đá", Color(0.18, 0.19, 0.205)],
	["light_grey", "Xám nhạt", Color(0.30, 0.307, 0.32)],
	["tournament_blue", "Xanh thi đấu", Color(0.065, 0.185, 0.30)],
	["powder_blue", "Xanh nhẹ", Color(0.225, 0.31, 0.375)],
	["electric_blue", "Xanh tươi", Color(0.05, 0.24, 0.42)],
	["green", "Xanh lá", Color(0.045, 0.20, 0.13)],
	["burgundy", "Đỏ mận", Color(0.225, 0.05, 0.07)],
	["camel", "Vàng cát", Color(0.36, 0.285, 0.20)],
	["purple", "Tím khói", Color(0.155, 0.085, 0.215)],   # cup prizes, see cup.gd
	["teal", "Xanh ngọc", Color(0.02, 0.215, 0.225)],
]

var _swatches: Array[Button] = []


func _ready() -> void:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(grid)
	for i in COLORS.size():
		var b := Button.new()
		b.text = COLORS[i][1]
		if not unlocked(i):
			b.text += "\n%s" % Cup.CUPS[Cup.giving("cloth", COLORS[i][0])]["name"]
			b.disabled = true
		b.custom_minimum_size = Vector2(169, 52)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 20)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_constant_override("line_spacing", -4)
		b.pressed.connect(func(): picked.emit(i))
		grid.add_child(b)
		_swatches.append(b)


## Marks the swatch in use.
func select(index: int) -> void:
	for i in _swatches.size():
		var c: Color = COLORS[i][2]
		c = Color(c.r * 1.7, c.g * 1.7, c.b * 1.7)   # about how the lamp shows it
		if not unlocked(i):
			c = c.darkened(0.45)
		var box := UiKit.box(c, 4, UiKit.IVORY)
		box.set_border_width_all(3 if i == index else 0)
		var ink := UiKit.INK if c.get_luminance() > 0.42 else UiKit.IVORY
		for part in ["font_color", "font_hover_color", "font_pressed_color"]:
			_swatches[i].add_theme_color_override(part, ink)
		_swatches[i].add_theme_color_override("font_disabled_color", Color(UiKit.IVORY, 0.65))
		for st in ["normal", "hover", "pressed", "disabled"]:
			_swatches[i].add_theme_stylebox_override(st, box)


static func index_of(id: String) -> int:
	for i in COLORS.size():
		if COLORS[i][0] == id:
			return i
	return 0


static func unlocked(index: int) -> bool:
	return Cup.owned("cloth", COLORS[index][0])


static func load_choice() -> int:
	return index_of(GameSettings.read("table/cloth"))


static func save_choice(index: int) -> void:
	GameSettings.write("table/cloth", COLORS[index][0])
