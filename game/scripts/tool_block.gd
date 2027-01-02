# Copyright (c) 2026 Bida Sim fork authors.
#
# tool_block.gd — the touch tools at one side: one plate cut into cells instead of a box for
# each. Single boxes take their gaps from the table, and rows of different length look strewn.
class_name ToolBlock
extends Control

static var cell := Vector2(84, 78)      # a tablet; on a phone smaller (main.gd, _build_hud)

var _columns: Array = []       # of buttons from top to bottom, null where there is none
var _at_right := false


func _init(at_right: bool) -> void:
	_at_right = at_right
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT if at_right else Control.PRESET_BOTTOM_LEFT)


## The block has to be in the tree by now: only there does a button grow smaller again.
func take(b: IconButton) -> void:
	if b.get_parent():
		b.get_parent().remove_child(b)
	b.theme_type_variation = "Cell"
	add_child(b)
	b.custom_minimum_size = cell
	b.visible = false


## Shows these and no others.
func lay(columns: Array) -> void:
	if columns == _columns:
		return
	_columns = columns
	var rows: int = columns[0].size()
	var all := Vector2(columns.size(), rows) * cell
	offset_left = -16 - all.x if _at_right else 16.0
	offset_right = offset_left + all.x
	offset_top = -16 - all.y
	offset_bottom = -16
	for b: Control in get_children():
		b.visible = false
	for x in columns.size():
		for y in rows:
			if columns[x][y]:
				columns[x][y].position = Vector2(x, y) * cell
				columns[x][y].size = cell
				columns[x][y].visible = true
	queue_redraw()


func _draw() -> void:
	if _columns.is_empty():
		return
	var rows: int = _columns[0].size()
	draw_style_box(UiKit.box(Color(UiKit.PANEL, 0.80), 12), Rect2(Vector2.ZERO, Vector2(_columns.size(), rows) * cell))
	var ink := Color(UiKit.IVORY, 0.13)
	for x in range(1, _columns.size()):
		for y in rows:
			draw_line(Vector2(x, y) * cell + Vector2(0, 12), Vector2(x, y + 1) * cell - Vector2(0, 12), ink, 1.0)
	for y in range(1, rows):
		for x in _columns.size():
			draw_line(Vector2(x, y) * cell + Vector2(12, 0), Vector2(x + 1, y) * cell - Vector2(12, 0), ink, 1.0)
