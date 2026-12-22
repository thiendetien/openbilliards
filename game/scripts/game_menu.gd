# Copyright (c) 2026 Bida Sim fork authors.
#
# game_menu.gd — the screens over the table: home, match set-up, pause, settings.
# It only collects choices; main.gd acts on the signals.
class_name GameMenu
extends CanvasLayer

signal play(cfg: Dictionary)        # {mode, race, names, ...}
signal resume
signal quit_to_home
signal command(method: String)      # something main.gd does at the table
signal settings_changed
signal cloth_picked(index: int)

const RACES := [3, 5, 7, 9]

var in_match := false
var _root: Control
var _back := Callable()             # what Esc / "Quay lại" does on this screen


func _init() -> void:
	layer = 10


func is_open() -> bool:
	return _root != null


func close() -> void:
	if _root:
		_root.queue_free()
		_root = null


func back() -> void:
	if _back.is_valid():
		_back.call()


# ---- screens ------------------------------------------------------------------
func home() -> void:
	in_match = false
	var v := _screen("BIDA SIM", Callable(), 0.0)
	v.add_child(UiKit.label("Bida 9 bi mô phỏng", 18, UiKit.DIM))
	v.add_child(_gap(10))
	v.add_child(UiKit.primary("Đấu với máy", versus, 320))
	v.add_child(UiKit.button("Hai người chơi", hotseat, 320))
	v.add_child(UiKit.button("Luyện tập", practice, 320))
	v.add_child(UiKit.button("Thống kê", statistics, 320))
	v.add_child(UiKit.button("Cài đặt", settings.bind(home), 320))
	if not GameSettings.mobile():   # phone apps do not quit themselves
		v.add_child(UiKit.button("Thoát", func(): get_tree().quit(), 320))


func versus() -> void:
	var v := _screen("Đấu với máy", home)
	_choice(v, "Trình độ máy", "match/ai_level", range(1, 6).map(func(n): return [n, AiPlayer.NAMES[n - 1]]))
	_race_row(v)
	v.add_child(_gap(6))
	v.add_child(UiKit.primary("Bắt đầu", func():
		var level: int = GameSettings.read("match/ai_level")
		play.emit({
			"mode": "ai",
			"race": GameSettings.read("match/race"),
			"names": [GameSettings.read("match/name1"), "Máy · " + AiPlayer.NAMES[level - 1]],
			"ai": [0, level],
		})))


func hotseat() -> void:
	var v := _screen("Hai người chơi", home)
	var names: Array[LineEdit] = []
	for i in 2:
		var e := LineEdit.new()
		e.text = GameSettings.read("match/name%d" % (i + 1))
		e.max_length = 16
		e.custom_minimum_size = Vector2(320, 50)
		names.append(e)
		_row(v, "Người %d" % (i + 1), e)
	_race_row(v)
	v.add_child(_gap(6))
	v.add_child(UiKit.primary("Bắt đầu", func():
		var out := []
		for i in 2:
			var n := names[i].text.strip_edges()
			out.append(n if n != "" else GameSettings.DEFAULTS["match/name%d" % (i + 1)])
			GameSettings.write("match/name%d" % (i + 1), out[i])
		play.emit({"mode": "hotseat", "race": GameSettings.read("match/race"), "names": out})))


func practice() -> void:
	var v := _screen("Luyện tập", home, 0.35, false)
	v.add_child(UiKit.primary("Đánh tự do", func(): play.emit({"mode": "practice"})))
	v.add_child(UiKit.label("Bài tập tính điểm", 18, UiKit.DIM))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for d in Practice.DRILLS:
		var b := UiKit.button("", func(): play.emit({"mode": "practice", "drill": d["id"]}), 470, 78)
		var pad := MarginContainer.new()
		pad.set_anchors_preset(Control.PRESET_FULL_RECT)
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side in ["left", "right"]:
			pad.add_theme_constant_override("margin_" + side, 16)
		b.add_child(pad)
		var col := UiKit.vbox(0)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pad.add_child(col)
		var head := UiKit.hbox(8)
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var name_l := UiKit.label(d["name"], 20)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(name_l)
		var rec := Practice.best(d["id"])
		head.add_child(UiKit.label("%d / %d" % [rec, Practice.top_score(d)], 18, UiKit.GOLD if rec > 0 else UiKit.DIM))
		col.add_child(head)
		var about := UiKit.label(d["about"], 14, UiKit.DIM)
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(about)
		grid.add_child(b)


func statistics() -> void:
	var v := _screen("Thống kê", home, 0.35, false)
	v.add_child(UiKit.label("Các trận đấu với máy", 18, UiKit.DIM))
	var top := UiKit.hbox(12)
	v.add_child(top)
	for f in [
		["Tỉ lệ vào bi", Stats.rate("pots", "shots")],
		["Tỉ lệ thắng trận", Stats.rate("won", "matches")],
		["Dọn bàn một lượt", str(Stats.n("run_outs"))],
		["Chuỗi thắng dài nhất", str(Stats.n("best_streak"))],
	]:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.box(Color(1, 1, 1, 0.055), 12, Color.TRANSPARENT, 18))
		card.custom_minimum_size = Vector2(228, 104)
		var c := UiKit.vbox(0)
		c.alignment = BoxContainer.ALIGNMENT_CENTER
		c.add_child(UiKit.label(f[1], 40, UiKit.GOLD))
		c.add_child(UiKit.label(f[0], 16, UiKit.DIM))
		card.add_child(c)
		top.add_child(card)
	var cols := UiKit.hbox(48)
	v.add_child(cols)
	var racks := Stats.n("racks")
	var games := [
		["Trận thắng", "%d / %d" % [Stats.n("won"), Stats.n("matches")]],
		["Ván thắng", "%d / %d" % [Stats.n("racks_won"), racks]],
		["Chuỗi thắng hiện tại", str(Stats.n("streak"))],
		["Phá rồi dọn luôn", str(Stats.n("break_runs"))],
		["Nhiều bi nhất một lượt", str(Stats.n("best_run"))],
		["Phá có bi vào lỗ", Stats.rate("break_pots", "breaks")],
		["Lỗi mỗi ván", "%.1f" % (float(Stats.n("fouls")) / racks) if racks > 0 else "–"],
	]
	var levels := [["Thắng theo trình độ máy", ""]]
	for i in AiPlayer.NAMES.size():
		levels.append([AiPlayer.NAMES[i], "%d / %d" % [Stats.n("won_%d" % (i + 1)), Stats.n("matches_%d" % (i + 1))]])
	for list in [games, levels]:
		var col := UiKit.vbox(6)
		cols.add_child(col)
		for f in list:
			var h := UiKit.hbox()
			h.custom_minimum_size.x = 450
			var l := UiKit.label(f[0], 18, UiKit.DIM)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(l)
			h.add_child(UiKit.label(f[1], 18))
			col.add_child(h)
	var wipe := UiKit.button("Xóa thống kê", Callable(), 200, 46)
	wipe.size_flags_horizontal = Control.SIZE_SHRINK_END
	wipe.pressed.connect(func():   # the second press does it
		if wipe.text == "Xóa thống kê":
			wipe.text = "Bấm lần nữa để xóa"
			return
		Stats.reset()
		statistics())
	v.add_child(wipe)


## `kind`: "match", "free" practice or a "drill".
func pause(kind: String) -> void:
	in_match = true
	var go := func(): resume.emit()
	var v := _screen("Tạm dừng", go, 0.55)
	v.add_child(UiKit.primary("Chơi tiếp", go, 320))
	for c in {
		"free": [["Đánh lại cú vừa rồi", "undo"], ["Tự xếp bi", "_toggle_edit"], ["Xếp lại bi", "_rerack"], ["Bài tập", "pick_drill"]],
		"drill": [["Làm lại bài này", "_rerack"], ["Bài khác", "pick_drill"]],
	}.get(kind, []):
		v.add_child(UiKit.button(c[0], func(): command.emit(c[1]), 320))
	v.add_child(UiKit.button("Cài đặt", settings.bind(pause.bind(kind)), 320))
	v.add_child(UiKit.button("Về menu chính", func(): quit_to_home.emit(), 320))


func settings(from: Callable) -> void:
	var v := _screen("Cài đặt", from, 0.55 if in_match else 0.35, false)
	var cols := UiKit.hbox(36)
	v.add_child(cols)
	var l := UiKit.vbox(10)
	cols.add_child(l)
	_slider(l, "Âm lượng", "sound/volume", 0.0, 1.0, 0.05, "%.0f%%", 100.0)
	_slider(l, "Tốc độ ngắm", "control/aim", 0.3, 2.5, 0.1, "%.1f", 1.0)
	_slider(l, "Độ nhạy lực", "control/stroke", 0.5, 3.0, 0.1, "%.1f", 1.0)
	_choice(l, "Kiểu đánh", "control/style", [["stroke", "Đẩy cơ"], ["drag", "Kéo-thả"], ["slider", "Thanh lực"]])
	for aid in AimGuide.AIDS:
		_choice(l, AimGuide.AIDS[aid], "aim/" + aid, AimGuide.options(aid))
	_choice(l, "Đồ họa", "video/graphics", [["auto", "Tự động"], ["low", "Thấp"], ["medium", "Vừa"], ["high", "Cao"]])
	_choice(l, "Hiện FPS", "video/fps", [[false, "Tắt"], [true, "Bật"]])
	var r := UiKit.vbox(8)
	cols.add_child(r)
	r.add_child(UiKit.label("Màu nỉ", 18, UiKit.DIM))
	var pick := ClothPicker.new()
	pick.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	r.add_child(pick)
	pick.select(ClothPicker.load_choice())
	pick.picked.connect(func(i):
		pick.select(i)
		cloth_picked.emit(i))


# ---- pieces -------------------------------------------------------------------
## A fresh panel with a title and, when there is somewhere to go back to, a button.
func _screen(title: String, back_to: Callable, dim := 0.35, narrow := true) -> VBoxContainer:
	close()
	_back = back_to
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, dim)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.theme = UiKit.theme()
	add_child(shade)
	_root = shade
	var side := MarginContainer.new()
	side.set_anchors_preset(Control.PRESET_FULL_RECT)
	side.add_theme_constant_override("margin_left", 70)   # clear of a phone's notch
	side.add_theme_constant_override("margin_right", 70)
	shade.add_child(side)
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if narrow else Control.SIZE_SHRINK_CENTER
	side.add_child(panel)
	var v := UiKit.vbox()
	panel.add_child(v)
	var head := UiKit.hbox(20)
	v.add_child(head)
	var l := UiKit.label(title, 34 if back_to.is_valid() else 46, UiKit.GOLD)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(l)
	if back_to.is_valid():
		head.add_child(UiKit.button("Quay lại", back_to, 120, 44))
	return v


func _gap(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


func _row(v: Container, title: String, c: Control) -> void:
	var h := UiKit.hbox(14)
	var l := UiKit.label(title, 18, UiKit.DIM)
	l.custom_minimum_size.x = 130
	h.add_child(l)
	h.add_child(c)
	v.add_child(h)


func _race_row(v: Container) -> void:
	_choice(v, "Đua tới", "match/race", RACES.map(func(n): return [n, "%d ván" % n]))


## Buttons of which one is on, bound to a setting. `options` = [[value, text], ...].
func _choice(v: Container, title: String, key: String, options: Array) -> void:
	var h := UiKit.hbox(6)
	var group := ButtonGroup.new()
	for o in options:
		var b := UiKit.button(o[1], func():
			GameSettings.write(key, o[0])
			settings_changed.emit(), 76, 48)
		b.toggle_mode = true
		b.button_group = group
		b.set_pressed_no_signal(GameSettings.read(key) == o[0])
		b.add_theme_font_size_override("font_size", 17)
		h.add_child(b)
	_row(v, title, h)


func _slider(v: Container, title: String, key: String, lo: float, hi: float, step: float, fmt: String, mul: float) -> void:
	var h := UiKit.hbox(10)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = GameSettings.read(key)
	s.custom_minimum_size = Vector2(270, 48)
	s.focus_mode = Control.FOCUS_NONE
	var val := UiKit.label(fmt % (s.value * mul), 18)
	val.custom_minimum_size.x = 56
	s.value_changed.connect(func(x):
		val.text = fmt % (x * mul)
		GameSettings.write(key, x)
		settings_changed.emit())
	h.add_child(s)
	h.add_child(val)
	_row(v, title, h)
