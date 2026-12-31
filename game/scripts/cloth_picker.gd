# Copyright (c) 2026 Bida Sim fork authors.
#
# cloth_picker.gd — the cloth colours on offer, and the swatches that pick one, with the
# halls to play in beside them. The choice is remembered (GameSettings).
class_name ClothPicker
extends PanelContainer

signal picked(index: int)
signal refused(index: int)         # it has still to be won or bought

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

const HALLS := {"studio": "The Studio", "street": "Rainy Street", "hanoi": "Hanoi", "emerald": "Emerald Arena", "red": "Velvet Theatre", "club": "Nine Ball Club"}   # pictures: assets/halls (tools/hall_pictures.gd)

var across := 6
var cell := Vector2(90, 48)

var _swatches: Array[Button] = []
var _chosen := -1


func _ready() -> void:
	var grid := Slant.Column.new(8)
	var row: HBoxContainer
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(grid)
	for i in COLORS.size():
		var b := Button.new()
		if not unlocked(i):
			b.set_meta("sfx", "no")
		else:
			b.set_meta("sfx", "step")
		b.custom_minimum_size = cell
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		for st in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		b.pressed.connect(func(): (picked if unlocked(i) else refused).emit(i))
		b.draw.connect(_draw_swatch.bind(b, i))
		if i % across == 0:
			row = UiKit.hbox(8)
			grid.add_child(row)
		row.add_child(b)
		_swatches.append(b)
	for i in posmod(-COLORS.size(), across):          # the last row keeps the widths of the others
		var gap := Control.new()
		gap.custom_minimum_size = cell
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(gap)


## Marks the swatch in use.
func select(index: int) -> void:
	_chosen = index
	for b in _swatches:
		b.queue_redraw()


## A piece of the cloth itself, the lamp on its upper half; a padlock on what has still to be
## won, the price on what coins buy.
func _draw_swatch(b: Button, i: int) -> void:
	var r := Rect2(Vector2.ZERO, b.size)
	var ci := b.get_canvas_item()
	var c := shown(i)
	if not unlocked(i):
		c = c.darkened(0.5)
	MenuTile.cover(b, TableBuilder.twill(), Slant.shape(r), Vector2(0.5, 0.5), Color(c * 1.2, 1.0), 2.2)
	Slant.band(ci, r, 0.0, r.size.y * 0.5, Color(1, 1, 1, 0.13), Color(1, 1, 1, 0.0))
	Slant.band(ci, r, r.size.y * 0.4, r.size.y, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.34))
	var cost := Wallet.price("cloth", COLORS[i][0])
	if not unlocked(i) and cost > 0:
		PurseView.price(b, r.get_center().x + 22.0, r.get_center().y + 6.0, cost, 17)
	elif not unlocked(i):
		var m := r.get_center() + Vector2(0, 3)
		b.draw_arc(m + Vector2(0, -6), 6.0, PI, TAU, 16, UiKit.IVORY, 2.6, true)
		b.draw_rect(Rect2(m + Vector2(-9, -6), Vector2(18, 14)), UiKit.IVORY)
	Slant.edges(ci, r, Slant.BRIGHT if i == _chosen else Slant.BLUE, 1.0 if i == _chosen else 0.0)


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
	return Wallet.owned("cloth", COLORS[index][0])


static func load_choice() -> int:
	var i := index_of(GameSettings.read("table/cloth"))
	return i if unlocked(i) else 0


static func save_choice(index: int) -> void:
	GameSettings.write("table/cloth", COLORS[index][0])
