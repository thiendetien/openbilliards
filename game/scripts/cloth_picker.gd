# Copyright (c) 2026 Bida Sim fork authors.
#
# cloth_picker.gd — the cloth colours on offer, and the swatches that pick one, with the
# halls to play in beside them. The choice is remembered (GameSettings).
class_name ClothPicker
extends PanelContainer

signal picked(index: int)

# id (saved), name shown, albedo. The first is the default.
const COLORS := [
	["light_grey", "Xám nhạt", Color(0.288, 0.294, 0.307)],
	["charcoal", "Đen than", Color(0.125, 0.128, 0.135)],
	["slate", "Xám đá", Color(0.18, 0.19, 0.205)],
	["tournament_blue", "Xanh thi đấu", Color(0.065, 0.185, 0.30)],
	["powder_blue", "Xanh nhẹ", Color(0.21, 0.345, 0.43)],
	["electric_blue", "Xanh tươi", Color(0.0, 0.26, 0.50)],
	["green", "Xanh lá", Color(0.045, 0.20, 0.13)],
	["burgundy", "Đỏ mận", Color(0.225, 0.05, 0.07)],
	["camel", "Vàng cát", Color(0.36, 0.285, 0.20)],
	["purple", "Tím khói", Color(0.155, 0.085, 0.215)],   # cup prizes, see cup.gd
	["teal", "Xanh ngọc", Color(0.02, 0.215, 0.225)],
]

const HALLS := {"studio": "The Studio", "hanoi": "Hanoi", "emerald": "Emerald Arena", "red": "Velvet Theatre", "blue": "Blue Arena"}   # pictures: assets/halls (tools/hall_pictures.gd)

const ACROSS := 6

var cell := Vector2(90, 48)

var _swatches: Array[Button] = []


func _ready() -> void:
	var grid := Slant.Column.new(8)
	var row: HBoxContainer
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(grid)
	for i in COLORS.size():
		var b := Button.new()
		if not unlocked(i):
			b.text = "Khóa"
			b.disabled = true
		b.custom_minimum_size = cell
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(func(): picked.emit(i))
		if i % ACROSS == 0:
			row = UiKit.hbox(8)
			grid.add_child(row)
		row.add_child(b)
		_swatches.append(b)
	for i in posmod(-COLORS.size(), ACROSS):          # the last row keeps the widths of the others
		var gap := Control.new()
		gap.custom_minimum_size = cell
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(gap)


## Marks the swatch in use.
func select(index: int) -> void:
	for i in _swatches.size():
		var c := shown(i)
		if not unlocked(i):
			c = c.darkened(0.45)
		var box := Slant.Box.new(c.lightened(0.10), c.darkened(0.15), UiKit.IVORY, 1.0 if i == index else 0.0, 6).even()
		var ink := UiKit.INK if c.get_luminance() > 0.42 else UiKit.IVORY
		for part in ["font_color", "font_hover_color", "font_pressed_color"]:
			_swatches[i].add_theme_color_override(part, ink)
		_swatches[i].add_theme_color_override("font_disabled_color", Color(UiKit.IVORY, 0.65))
		for st in ["normal", "hover", "pressed", "disabled"]:
			_swatches[i].add_theme_stylebox_override(st, box)


## About how the lamp shows it.
static func shown(index: int) -> Color:
	var c: Color = COLORS[index][2]
	return Color(c.r * 1.7, c.g * 1.7, c.b * 1.7)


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
