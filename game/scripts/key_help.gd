# Copyright (c) 2026 Bida Sim fork authors.
#
# key_help.gd — the sheet of controls (H): a mouse with what it does, and the few keys one needs.
# Only what is of use in the game being played. Other keys (T, [ ], B, P, L, N, C, arrows) work too;
# those that matter for a shot are named beside it at that moment (main.gd, _keys_now).
class_name KeyHelp
extends ColorRect

const KEYS := [
	["Shift", "giữ: ngắm thật chậm"],
	["R", "giữ và rê: nâng cơ"],
	["1 2 3", "cơ đánh, cơ phá, cơ nhảy"],
	["V", "giữ và rê: nhìn quanh"],
	["Tab", "nhìn toàn bàn"],
	["X", "xem lại cú vừa rồi"],
	["Phím cách", "tua khi bi đang chạy"],
	["Esc", "tạm dừng, cài đặt"],
]
const ALONE := ["X", "Phím cách"]      # not in a match online
const PRACTICE := [
	["Z", "đánh lại cú vừa rồi"],
	["F", "xếp lại bi"],
	["D", "điểm chết trên bi"],
	["G", "tia laser về lỗ"],
]
const STRIKE := {
	"stroke": "Giữ, kéo về rồi đẩy ra để đánh",
	"drag": "Giữ, kéo về rồi thả ra để đánh",
	"slider": "Chọn lực ở dưới, phím cách để đánh",
}
const WIDE := 860.0
const MOUSE := Rect2(WIDE * 0.5 - 70, 14, 140, 218)


func _init() -> void:
	theme = UiKit.theme()
	color = Color(0, 0, 0, 0.5)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## `style`: control/style. `calls`: a game in which pockets are called.
func flip(style: String, calls: bool, practice: bool, online := false) -> void:
	visible = not visible
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if not visible:
		return
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 0, Color.TRANSPARENT, 36))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	var v := UiKit.vbox(18)
	panel.add_child(v)
	var head := UiKit.hbox(12)
	v.add_child(head)
	var title := UiKit.label("Điều khiển", 44, UiKit.IVORY, UiKit.LOUD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_key(head, "H", "đóng", 0.0)
	v.add_child(_mouse(style, calls))
	_keys(v, KEYS.filter(func(k): return not (online and k[0] in ALONE)))
	if practice:
		v.add_child(UiKit.label("Luyện tập", 24, UiKit.GOLD, UiKit.HEAD))
		_keys(v, PRACTICE)


func _keys(v: Container, keys: Array) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for k: Array in keys:
		var row := UiKit.hbox(14)
		row.custom_minimum_size.x = (WIDE - 24.0) * 0.5
		grid.add_child(row)
		_key(row, k[0], k[1], 104.0)


func _key(row: Container, key: String, what: String, wide: float) -> void:
	var cap := UiKit.label(key, 20, UiKit.INK, UiKit.HEAD)
	cap.custom_minimum_size = Vector2(wide, 34)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.add_theme_stylebox_override("normal", Slant.Box.new(UiKit.IVORY, UiKit.IVORY, 12))
	row.add_child(cap)
	row.add_child(UiKit.label(what, 20, UiKit.IVORY))


## The mouse in the middle, what each part of it does beside it.
func _mouse(style: String, calls: bool) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(WIDE, 240)
	var r := MOUSE
	# where on the mouse, left or right of it, how high the words stand, and the words
	var says := [
		[Vector2(r.position.x + 32, 62), -1, 40.0, "Chuột trái", STRIKE.get(style, "")],
		[Vector2(r.position.x + 40, 172), -1, 158.0, "Rê chuột", "Ngắm, lên xuống là nghiêng góc nhìn"],
		[Vector2(r.end.x - 32, 62), 1, 18.0, "Chuột phải", "Giữ và rê: chọn áp phê"],
		[Vector2(r.get_center().x, 62), 1, 94.0, "Lăn chuột", "Phóng to, thu nhỏ"],
	]
	if calls:
		says.append([Vector2(r.get_center().x, 76), 1, 170.0, "Nút giữa (hoặc K)", "Giữ, đưa về phía lỗ rồi thả: gọi lỗ"])
	for s: Array in says:
		var box := UiKit.vbox(0)
		box.position = Vector2(0.0 if s[1] < 0 else r.end.x + 44.0, s[2] - 16.0)
		box.size.x = r.position.x - 44.0
		c.add_child(box)
		for line: Array in [[s[3], 24, UiKit.GOLD, UiKit.HEAD], [s[4], 19, UiKit.IVORY, UiKit.BODY]]:
			var l := UiKit.label(line[0], line[1], line[2], line[3])
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if s[1] < 0 else HORIZONTAL_ALIGNMENT_LEFT
			box.add_child(l)
	c.draw.connect(func():
		var body := StyleBoxFlat.new()
		body.bg_color = UiKit.RAISED
		body.border_color = UiKit.IVORY
		body.set_border_width_all(3)
		body.set_corner_radius_all(66)
		body.corner_detail = 16
		c.draw_style_box(body, r)
		var mid := r.get_center().x
		c.draw_line(Vector2(r.position.x + 2, 104), Vector2(r.end.x - 2, 104), UiKit.IVORY, 3.0)
		c.draw_line(Vector2(mid, r.position.y), Vector2(mid, 104), UiKit.IVORY, 3.0)
		var wheel := StyleBoxFlat.new()
		wheel.bg_color = UiKit.GOLD
		wheel.border_color = UiKit.RAISED
		wheel.set_border_width_all(4)
		wheel.set_corner_radius_all(12)
		c.draw_style_box(wheel, Rect2(mid - 12, 40, 24, 48))
		for s: Array in says:
			var to := Vector2(r.position.x - 30.0 if s[1] < 0 else r.end.x + 30.0, s[2])
			var bend := Vector2(to.x + 22.0 * -s[1], to.y)
			c.draw_polyline(PackedVector2Array([to, bend, s[0]]), Color(UiKit.GOLD, 0.8), 2.0, true)
			c.draw_circle(s[0], 5.0, UiKit.GOLD, true, -1, true))
	return c
