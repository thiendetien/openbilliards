# Copyright (c) 2026 Bida Sim fork authors.
#
# key_help.gd — the sheet of mouse and keyboard controls (H).
class_name KeyHelp
extends PanelContainer

const KEYS := [
	["Ngắm và đánh", [
		["Rê ngang", "ngắm, giữ Shift để ngắm tinh"],
		["Rê dọc", "nghiêng góc nhìn"],
		["Chuột trái", "giữ để cầm cơ (hoặc S)"],
		["Chuột phải", "giữ và rê: áp phê, cả lúc cầm cơ (hoặc E)"],
		["R", "giữ và rê: nâng, hạ cơ"],
		["1  2  3", "cơ đánh, cơ phá, cơ nhảy"],
		["T", "đổi kiểu đánh"],
		["[  ]", "độ nhạy lực"],
		["B", "đặt lại bi cái"],
		["P", "gọi đẩy bi sau cú phá"],
	]],
	["Nhìn và luyện tập", [
		["Tab", "toàn bàn. Giữ: nhìn thẳng từ trên xuống"],
		["V", "giữ và rê: nhìn quanh"],
		["Bi đang chạy", "rê ngang: nhìn quanh, dọc: nâng hạ góc nhìn"],
		["Đặt bi cái", "giữ chuột phải và rê: xoay góc nhìn"],
		["Lăn chuột", "phóng to, thu nhỏ"],
		["Phím cách", "bi đang chạy: tua tới lúc dừng"],
		["X", "xem lại cú vừa rồi"],
		["C", "đổi màu nỉ"],
		["Z", "đánh lại cú vừa rồi (đánh tự do)"],
		["L", "tự xếp bi (đánh tự do)"],
		["F", "xếp lại bi, làm lại bài tập"],
		["D", "điểm chết trên bi (luyện tập)"],
		["N", "điểm chết, laser: đổi lỗ"],
		["G", "tia laser cắt bi về lỗ (luyện tập)"],
		["Esc", "tạm dừng"],
		["H", "đóng bảng này"],
	]],
]
const NOTES := [
	"Đẩy cơ: kéo chuột về phía bạn để lùi cơ, rồi đẩy ra. Đẩy càng nhanh bi đi càng mạnh. Giữ Shift thì lực còn một nửa.",
	"Kéo-thả: kéo chuột về càng xa càng mạnh, thả nút chuột là đánh.",
	"Bi cái sát băng: cứ đặt điểm đánh, cơ tự nâng cho vừa. Cơ càng dốc, đánh mạnh bi càng dễ nảy khỏi bàn.",
]


func _init() -> void:
	theme = UiKit.theme()
	add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 6, Color.TRANSPARENT, 32))
	set_anchors_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UiKit.vbox(16)
	add_child(v)
	var cols := UiKit.hbox(48)
	v.add_child(cols)
	for part in KEYS:
		var col := UiKit.vbox(6)
		cols.add_child(col)
		col.add_child(UiKit.label(part[0], 28, UiKit.IVORY, UiKit.TITLE))
		for k in part[1]:
			var row := UiKit.hbox(14)
			col.add_child(row)
			var cap := UiKit.label(k[0], 19, UiKit.IVORY, UiKit.HEAD)
			cap.custom_minimum_size = Vector2(96, 32)
			cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			var key := UiKit.box(UiKit.RAISED, 4, Color.TRANSPARENT, 6)
			key.border_color = UiKit.WELL
			key.border_width_bottom = 3
			cap.add_theme_stylebox_override("normal", key)
			row.add_child(cap)
			row.add_child(UiKit.label(k[1], 18, UiKit.DIM))
	for n in NOTES:
		var l := UiKit.label(n, 17)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
