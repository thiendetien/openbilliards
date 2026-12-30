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
signal online(what: String, code: String)   # "host", "join" a room, or "cancel" (online.gd)
signal scene(reel: String)          # what the camera does behind this screen (intro.gd)

const RACES := [3, 5, 7, 9]

var in_match := false
var _tab := "play"                # the settings page last looked at
var _root: Control
var _back := Callable()             # what Esc / "Quay lại" does on this screen
var _pressed := Vector2.INF         # where the finger came down beside the sheet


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


## A tap beside the sheet puts it away: in a game back to the table, else one screen back.
func _beside(ev: InputEvent) -> void:
	if not ev is InputEventMouseButton or ev.button_index != MOUSE_BUTTON_LEFT:
		return
	if ev.pressed:
		_pressed = ev.position
	elif ev.position.distance_to(_pressed) < 24.0 and _back.is_valid():
		# (deferred: the touch behind this click must not reach the table)
		(func(): resume.emit() if in_match else back()).call_deferred()


# ---- screens ------------------------------------------------------------------
func home() -> void:
	in_match = false
	if Legal.must_ask():
		consent()
		return
	close()
	scene.emit("home")
	_back = Callable()
	var side := TextureRect.new()   # darkness under the words, none over the table
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.set_color(0, Color(UiKit.PANEL, 0.96))
	fade.gradient.set_color(1, Color(UiKit.PANEL, 0.0))
	fade.gradient.add_point(0.55, Color(UiKit.PANEL, 0.86))
	side.texture = fade
	side.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	side.anchor_right = 0.52
	side.anchor_bottom = 1.0
	side.theme = UiKit.theme()
	add_child(side)
	_root = side
	var v := UiKit.vbox(2)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = maxf(64.0, UiKit.safe_inset().x + 16.0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_child(v)
	_fit.call_deferred(v)
	v.add_child(UiKit.label("Bida Sim", 88, UiKit.IVORY, UiKit.TITLE))
	v.add_child(_gap(14))
	var items := [["Đấu với máy", versus], ["Đấu với bạn qua mạng", friends], ["Giải đấu", cups], ["Hai người một máy", hotseat], ["Luyện tập", practice], ["Xưởng cơ", workshop.bind(home)],
		["Thống kê", statistics], ["Cài đặt", settings.bind(home)]]
	if not GameSettings.mobile():   # phone apps do not quit themselves
		items.append(["Thoát", func(): get_tree().quit()])
	for i in items:
		v.add_child(UiKit.button(i[0], i[1], 0, 52, "Big"))
	for c: Control in v.get_children():
		c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		if c is Button:
			c.custom_minimum_size.x = 330
			c.alignment = HORIZONTAL_ALIGNMENT_LEFT


func versus() -> void:
	var v := _screen("Đấu với máy", home)
	_choice(v, "Trình độ máy", "match/ai_level", range(1, 6).map(func(n): return [n, AiPlayer.NAMES[n - 1]]))
	_game_rows(v, versus)
	v.add_child(_gap(6))
	v.add_child(UiKit.primary("Chọn bàn", func():
		var level: int = GameSettings.read("match/ai_level")
		choose_table({
			"mode": "ai",
			"names": [GameSettings.read("match/name1"), "Máy (%s)" % AiPlayer.NAMES[level - 1].to_lower()],
			"ai": [0, level],
		}.merged(chosen_game()), versus)))


## The last step before a game: which hall and which cloth, with the real thing beside it.
func choose_table(cfg: Dictionary, from: Callable) -> void:
	var v := _screen("Chọn bàn", from, 0.0, false)
	scene.emit("table")
	var cards := UiKit.hbox(8)
	v.add_child(cards)
	var group := ButtonGroup.new()
	for id: String in ClothPicker.HALLS:
		var b := UiKit.button("", func():
			GameSettings.write("table/hall", id)
			settings_changed.emit(), 139, 118)
		b.toggle_mode = true
		b.button_group = group
		b.set_pressed_no_signal(GameSettings.read("table/hall") == id)
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, UiKit.box(UiKit.LINE if "pressed" in st else UiKit.RAISED, 4, UiKit.GOLD if "pressed" in st else Color.TRANSPARENT))
		var pic := TextureRect.new()
		pic.texture = load("res://assets/halls/%s.webp" % id)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.position = Vector2(4, 4)
		pic.size = Vector2(131, 74)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(pic)
		var l := UiKit.label(ClothPicker.HALLS[id], 19, UiKit.IVORY, UiKit.HEAD)
		l.position = Vector2(9, 84)
		b.add_child(l)
		cards.add_child(b)
	v.add_child(_gap(4))
	var cloth := _heading("")
	v.add_child(cloth)
	var pick := ClothPicker.new()
	v.add_child(pick)
	var pick_out := func(i: int):
		pick.select(i)
		cloth.text = "Màu nỉ: " + ClothPicker.COLORS[i][1].to_lower()
	pick_out.call(ClothPicker.load_choice())
	pick.picked.connect(func(i):
		pick_out.call(i)
		cloth_picked.emit(i))
	var locked := PackedStringArray()
	for i in ClothPicker.COLORS.size():
		if not ClothPicker.unlocked(i):
			locked.append(Cup.CUPS[Cup.giving("cloth", ClothPicker.COLORS[i][0])]["name"])
	if not locked.is_empty():
		v.add_child(UiKit.label("Màu bị khóa: thắng %s để mở" % ", ".join(locked), 17, UiKit.DIM))
	v.add_child(_gap(10))
	v.add_child(UiKit.primary("Vào bàn", func(): play.emit(cfg)))


func hotseat() -> void:
	var v := _screen("Hai người một máy", home)
	var both := UiKit.hbox(12)
	for i in 2:
		var e := _typed("match/name%d" % (i + 1), 16)
		e.custom_minimum_size.x = 230
		both.add_child(e)
	_row(v, "Hai người", both)
	_game_rows(v, hotseat)
	v.add_child(_gap(6))
	v.add_child(UiKit.primary("Chọn bàn", func():
		choose_table({"mode": "hotseat", "names": [GameSettings.read("match/name1"), GameSettings.read("match/name2")]}.merged(chosen_game()), hotseat)))


## A friend on their own device: open a room, or type the code of theirs. `error`: why it did
## not work a moment ago.
func friends(error := "") -> void:
	in_match = false
	var v := _screen("Đấu với bạn qua mạng", home, 0.35, false)
	var who := _typed("match/name1", 16)
	_row(v, "Tên bạn", who)
	var cols := UiKit.hbox(72)
	v.add_child(cols)
	var left := UiKit.vbox(12)
	cols.add_child(left)
	left.add_child(_heading("Tạo phòng"))
	left.add_child(UiKit.label("Chọn thể thức và thời gian,\nrồi đưa mã phòng cho bạn.", 20, UiKit.DIM))
	left.add_child(_gap(4))
	left.add_child(UiKit.primary("Tạo phòng", new_room, 360))
	var right := UiKit.vbox(12)
	cols.add_child(right)
	right.add_child(_heading("Vào phòng của bạn"))
	var code := UiKit.label("", 52, UiKit.GOLD, UiKit.TITLE)
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(code)
	var go := UiKit.primary("Vào phòng", func(): online.emit("join", code.text))
	var press := func(key: String):
		code.text = code.text.left(-1) if key == "⌫" else (code.text + key).left(5)
		go.disabled = code.text.length() < 5
	var pad := GridContainer.new()     # (a phone's own keyboard would cover half the screen)
	pad.columns = 5
	right.add_child(pad)
	for key in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]:
		pad.add_child(UiKit.button(key, press.bind(key), 60, 52))
	right.add_child(UiKit.button("Xóa số cuối", press.bind("⌫"), 0, 46))
	right.add_child(go)
	press.call("")
	code.custom_minimum_size.y = 62
	_root.set_meta("digits", press)
	if error != "":
		v.add_child(UiKit.label(error, 21, UiKit.RED))


func new_room() -> void:
	var v := _screen("Tạo phòng", friends, 0.35, false)
	_game_rows(v, new_room)
	GameSettings.write("online/secs", Online.wanted_secs())
	_choice(v, "Thời gian mỗi cú", "online/secs", Online.CLOCKS)
	_choice(v, "Thêm giờ mỗi ván", "online/exts", Online.EXTS)
	v.add_child(_gap(4))
	v.add_child(UiKit.primary("Mở phòng", func(): online.emit("host", "")))


## A text field bound to a setting; empty is the default again.
func _typed(key: String, most: int) -> LineEdit:
	var e := LineEdit.new()
	e.text = GameSettings.read(key)
	e.max_length = most
	e.custom_minimum_size = Vector2(360, 50)
	e.text_changed.connect(func(t: String):
		t = t.strip_edges()
		GameSettings.write(key, t if t != "" else GameSettings.DEFAULTS[key]))
	return e


## The code can be typed on a keyboard as well.
func _unhandled_key_input(ev: InputEvent) -> void:
	if _root == null or not _root.has_meta("digits") or not ev.pressed:
		return
	var c := char(ev.unicode)
	if ev.keycode == KEY_BACKSPACE:
		_root.get_meta("digits").call("⌫")
	elif c.is_valid_int():
		_root.get_meta("digits").call(c)


func dialling() -> void:
	var v := _room_screen("Đang kết nối")
	v.add_child(UiKit.label("Đang nối máy chủ…", 22, UiKit.DIM))


## My room is open: its code is all the friend needs. `guest`: I am in theirs, and they are away.
func room(code: String, guest := false) -> void:
	if guest:
		var w := _room_screen("Phòng %s" % code)
		w.add_child(UiKit.label("Người tạo phòng đang không mở game.\nHọ quay lại là bắt đầu.", 22, UiKit.DIM))
		return
	var v := _room_screen("Phòng của bạn")
	v.add_child(UiKit.label("Đưa mã này cho bạn của bạn", 22, UiKit.DIM))
	v.add_child(UiKit.label(code, 128, UiKit.GOLD, UiKit.TITLE))
	var copy := UiKit.button("Chép mã", Callable(), 320)
	copy.pressed.connect(func():
		DisplayServer.clipboard_set(code)
		copy.text = "Đã chép")
	v.add_child(copy)
	v.add_child(_gap(8))
	v.add_child(UiKit.label("Đang chờ người vào, có người là bắt đầu.", 19, UiKit.DIM))


## Only its button leaves it: a tap beside it must not close the room.
func _room_screen(title: String) -> VBoxContainer:
	var v := _screen(title, func():
		online.emit("cancel", "")
		friends(), 0.35, true, "Hủy")
	(_root as Control).gui_input.disconnect(_beside)
	return v


func practice() -> void:
	var v := _screen("Luyện tập", home, 0.35, false)
	var alone := UiKit.hbox(32)
	v.add_child(alone)
	var rec_solo: int = GameSettings.read("solo/best")
	alone.add_child(_line("Đánh tự do", "Không luật, tự xếp bi, đánh lại được", "", UiKit.DIM, func(): choose_table({"mode": "practice"}, practice), 480, 92))
	alone.add_child(_line("9 bi một mình", "Đủ luật 9 bi, hết bàn càng ít lượt càng tốt", "%d lượt" % rec_solo if rec_solo > 0 else "",
		UiKit.GOLD, func(): choose_table({"mode": "solo"}, practice), 480, 92))
	_rack_row(v)
	var aids := UiKit.hbox(48)     # (aim_marks.gd)
	v.add_child(aids)
	_choice(aids, "Điểm chết trên bi", "practice/spot", [[false, "Tắt"], [true, "Bật"]])
	_choice(aids, "Laser về lỗ", "practice/laser", [[false, "Tắt"], [true, "Bật"]])
	v.add_child(_heading("Bài tập tính điểm"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 32)
	grid.add_theme_constant_override("v_separation", 0)
	v.add_child(grid)
	for d in Practice.DRILLS:
		var rec := Practice.best(d["id"])
		grid.add_child(_line(d["name"], d["about"], "%d / %d" % [rec, Practice.top_score(d)],
			UiKit.GOLD if rec > 0 else UiKit.DIM, func(): play.emit({"mode": "practice", "drill": d["id"]}), 480, 92))


## The cups, or straight to the one under way.
func cups() -> void:
	if not Cup.current().is_empty() and not Cup.finished():
		bracket()
		return
	var v := _screen("Giải đấu", home, 0.35, false)
	v.add_child(UiKit.label("Tám người, thua một trận là dừng. Vô địch thì mở giải sau và nhận thưởng.", 19, UiKit.DIM))
	var list := UiKit.vbox(0)
	v.add_child(list)
	for i in Cup.CUPS.size():
		var c: Dictionary = Cup.CUPS[i]
		var won := Cup.wins(i)
		var state := "Vô địch %d lần" % won if won > 0 else ("Tham gia" if Cup.open(i) else "Thắng %s để mở" % Cup.CUPS[i - 1]["name"])
		var b := _line(c["name"], "Đua %d ván, chung kết gặp máy %s. Thưởng %s." % [
			c["race"], AiPlayer.NAMES[c["levels"][2] - 1].to_lower(), Cup.prizes(i)], state,
			UiKit.GOLD if Cup.open(i) else UiKit.DIM, func():
				Cup.enter(i)
				bracket(), 860, 86)
		b.disabled = not Cup.open(i)
		b.modulate.a = 1.0 if Cup.open(i) else 0.5
		list.add_child(b)


## The draw of the cup under way, or how the last one ended.
func bracket() -> void:
	var run := Cup.current()
	if run.is_empty():
		cups()
		return
	var cup: Dictionary = Cup.CUPS[run["cup"]]
	var v := _screen(cup["name"], home, 0.35, false)
	var cols := UiKit.hbox(28)
	cols.custom_minimum_size = Vector2(960, 400)
	v.add_child(cols)
	for r in 3:
		var col := UiKit.vbox(10)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(col)
		col.add_child(_heading(Cup.ROUNDS[r]))
		for k in 4 >> r:
			var m: Array = run["rounds"][r][k] if r < run["rounds"].size() else []
			var hold := CenterContainer.new()   # each match sits level with the two that feed it
			hold.size_flags_vertical = Control.SIZE_EXPAND_FILL
			hold.add_child(_match_box(run, m))
			col.add_child(hold)
	if Cup.finished():
		v.add_child(UiKit.label("Bạn dừng bước ở %s" % Cup.ROUNDS[run["round"]].to_lower() if run["out"] else "Bạn vô địch!", 30, UiKit.GOLD, UiKit.HEAD))
		v.add_child(UiKit.primary("Các giải đấu", func():
			Cup.leave()
			cups()))
		return
	var foe := Cup.opponent()
	var foot := UiKit.hbox(12)
	v.add_child(foot)
	var go := UiKit.primary("%s: gặp %s (%s)" % [Cup.ROUNDS[run["round"]], foe[0], AiPlayer.NAMES[foe[1] - 1].to_lower()], func():
		choose_table({
			"mode": "cup", "race": cup["race"], "ai": [0, foe[1]],
			"names": [GameSettings.read("match/name1"), foe[0]],
		}, bracket))
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(go)
	_confirmed(foot, "Bỏ giải", func():
		Cup.leave()
		cups())


func _match_box(run: Dictionary, m: Array) -> Control:
	var box := PanelContainer.new()
	var mine: bool = not m.is_empty() and m[0] == 0
	box.add_theme_stylebox_override("panel", UiKit.box(UiKit.RAISED, 4, UiKit.GOLD if mine else Color.TRANSPARENT, 14))
	box.custom_minimum_size = Vector2(280, 72)
	var col := UiKit.vbox(0)
	box.add_child(col)
	for side in 2:
		var h := UiKit.hbox()
		col.add_child(h)
		var who := "…"
		var score := ""
		var lost := false
		if not m.is_empty():
			who = GameSettings.read("match/name1") if m[side] == 0 else run["people"][m[side]][0]
			score = str(m[2 + side]) if m[2 + side] >= 0 else ""
			lost = m[2 + side] < m[3 - side]
		var l := UiKit.label(who, 19, UiKit.DIM if lost or m.is_empty() else UiKit.IVORY)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		h.add_child(UiKit.label(score, 21, UiKit.DIM if lost else UiKit.GOLD, UiKit.TITLE))
	return box


## A button that acts on its second press.
func _confirmed(v: Container, text: String, act: Callable) -> void:
	var b := UiKit.button(text, Callable(), 170, 52)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func():
		if b.text == text:
			b.text = "Bấm lần nữa"
		else:
			act.call())
	v.add_child(b)


func statistics() -> void:
	var v := _screen("Thống kê", home, 0.35, false)
	v.add_child(UiKit.label("Tính các trận đấu với máy.", 19, UiKit.DIM))
	var top := UiKit.hbox(0)
	v.add_child(top)
	for f in [
		["Tỉ lệ vào bi", Stats.rate("pots", "shots")],
		["Tỉ lệ thắng trận", Stats.rate("won", "matches")],
		["Dọn bàn một lượt", str(Stats.n("run_outs"))],
		["Chuỗi thắng dài nhất", str(Stats.n("best_streak"))],
	]:
		var c := UiKit.vbox(-6)
		c.custom_minimum_size.x = 240
		c.add_child(UiKit.label(f[1], 76, UiKit.GOLD if f[1] != "–" and f[1] != "0" else UiKit.DIM, UiKit.TITLE))
		c.add_child(UiKit.label(f[0], 18))
		top.add_child(c)
	v.add_child(_gap(8))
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
	var levels := []
	for i in AiPlayer.NAMES.size():
		levels.append([AiPlayer.NAMES[i], "%d / %d" % [Stats.n("won_%d" % (i + 1)), Stats.n("matches_%d" % (i + 1))]])
	for list in [["Ván và trận", games], ["Thắng theo trình độ máy", levels]]:
		var col := UiKit.vbox(5)
		cols.add_child(col)
		col.add_child(_heading(list[0]))
		for f in list[1]:
			var h := UiKit.hbox()
			h.custom_minimum_size.x = 450
			var l := UiKit.label(f[0], 19, UiKit.DIM)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(l)
			h.add_child(UiKit.label(f[1], 21, UiKit.IVORY, UiKit.HEAD))
			col.add_child(h)
	_confirmed(v, "Xóa thống kê", func():
		Stats.reset()
		statistics())


## `kind`: "match", "free" practice or a "drill".
func pause(kind: String) -> void:
	in_match = true
	var go := func(): resume.emit()
	var over_net := kind == "online"   # the match goes on meanwhile
	var v := _screen("Đang đấu" if over_net else "Tạm dừng", go, 0.55, true, "")
	v.add_child(UiKit.primary("Chơi tiếp", go, 320))
	for c in {
		"free": [["Đánh lại cú vừa rồi", "undo"], ["Tự xếp bi", "_toggle_edit"], ["Xếp lại bi", "_rerack"], ["Bài tập", "pick_drill"]],
		"solo": [["Đánh lại cú vừa rồi", "undo"], ["Bỏ ván này, xếp ván mới", "new_solo_rack"]],
		"drill": [["Đánh lại cú vừa rồi", "undo"], ["Làm lại bài này", "_rerack"], ["Bài khác", "pick_drill"]],
	}.get(kind, []):
		v.add_child(UiKit.button(c[0], func(): command.emit(c[1]), 320))
	if not over_net:
		v.add_child(UiKit.button("Xưởng cơ", workshop.bind(pause.bind(kind)), 320))
	v.add_child(UiKit.button("Cài đặt", settings.bind(pause.bind(kind)), 320))
	v.add_child(UiKit.button("Rời phòng" if over_net else "Về menu chính", func(): quit_to_home.emit(), 320))


func settings(from: Callable) -> void:
	var v := _screen("Cài đặt", from, 0.55 if in_match else 0.35, false)
	v.custom_minimum_size.x = 700
	var tabs := PanelContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	UiKit.segments(tabs, [["play", "Điều khiển"], ["look", "Hình và tiếng"], ["about", "Giới thiệu"]], _tab, func(t):
		_tab = t
		settings(from), 160, 50)
	v.add_child(tabs)
	v.add_child(_gap(8))
	match _tab:
		"play":
			_choice(v, "Kiểu đánh", "control/style", [["stroke", "Đẩy cơ"], ["drag", "Kéo-thả"], ["slider", "Thanh lực"]])
			_slider(v, "Tốc độ ngắm", "control/aim", 0.3, 2.5, 0.1, "%.1f", 1.0)
			_slider(v, "Độ nhạy lực", "control/stroke", 0.5, 3.0, 0.1, "%.1f", 1.0)
		"look":
			_choice(v, "Đồ họa", "video/graphics", [["auto", "Tự động"], ["low", "Thấp"], ["medium", "Vừa"], ["high", "Cao"]])
			_choice(v, "Giới hạn FPS", "video/max_fps", [[0, "Theo màn hình"], [60, "60"]])
			_slider(v, "Cỡ bi khi ngắm", "video/aim_zoom", 1.0, 3.0 if UiKit.phone() else 2.0, 0.1, "%.0f%%", 100.0)
			_choice(v, "Cảnh quay mở đầu", "video/intro", [[true, "Bật"], [false, "Tắt"]])
			_choice(v, "Hiện FPS", "video/fps", [[false, "Tắt"], [true, "Bật"]])
			_slider(v, "Âm lượng", "sound/volume", 0.0, 1.0, 0.05, "%.0f%%", 100.0)
		"about":
			for p in [["privacy", "Chính sách quyền riêng tư", "Game lưu gì và không lưu gì"], ["terms", "Điều khoản sử dụng", "Bạn được làm gì với game"]]:
				v.add_child(_line(p[1], p[2], "", UiKit.DIM, func(): _read(p[1], Legal.page(p[0]), settings.bind(from)), 700, 72))
			v.add_child(_line("Giấy phép", "Phần mềm và phông chữ của người khác có trong game", "", UiKit.DIM, notices.bind(from), 700, 72))


## Before the first game on a phone or tablet. There is no way round it.
func consent() -> void:
	var v := _screen("Trước khi chơi", Callable(), 0.35, false, "")
	for t in ["Game không cần tài khoản và không lưu dữ liệu cá nhân của bạn.",
			"Cài đặt, thống kê và tiến trình chỉ lưu trên máy của bạn.",
			"Khi đấu với bạn qua mạng, người cùng phòng thấy tên bạn đặt."]:
		v.add_child(UiKit.label(t, 22))
	v.add_child(_gap(6))
	for p in [["privacy", "Chính sách quyền riêng tư"], ["terms", "Điều khoản sử dụng"]]:
		var b := UiKit.button("Đọc " + p[1].to_lower(), func(): _read(p[1], Legal.page(p[0]), consent), 420, 56)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(b)
	v.add_child(_gap(6))
	v.add_child(UiKit.label("Bấm nút dưới đây là bạn đồng ý với cả hai.", 19, UiKit.DIM))
	v.add_child(UiKit.primary("Đồng ý và chơi", func():
		Legal.agree()
		home()))


func notices(from: Callable) -> void:
	var v := _screen("Giấy phép", settings.bind(from), 0.55 if in_match else 0.35, false)
	for n in Legal.notices():
		v.add_child(_line(n[0], n[1], "", UiKit.DIM, func(): _read(n[0], n[2].call(), notices.bind(from)), 700, 62))


## A long text to scroll through.
func _read(title: String, text: String, back_to: Callable) -> void:
	var v := _screen(title, back_to, 0.55 if in_match else 0.35, false)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(860, 240)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var col := UiKit.vbox(0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	var lines := text.split("\n")   # in pieces: one label of a whole licence is slow to lay out
	for i in range(0, lines.size(), 40):
		var l := UiKit.label("\n".join(lines.slice(i, i + 40)), 20)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 820
		col.add_child(l)


## The player's own cue, put together from parts.
func workshop(from: Callable) -> void:
	close()
	scene.emit("home")
	_back = from
	var w := Workshop.new()
	w.done.connect(back)
	w.changed.connect(settings_changed.emit)
	add_child(w)
	_root = w


# ---- pieces -------------------------------------------------------------------
## A fresh sheet down the left side, its edge a rail of the table, with a title and
## a way back. `narrow`: a short list of buttons.
func _screen(title: String, back_to: Callable, dim := 0.35, narrow := true, back := "Quay lại") -> VBoxContainer:
	close()
	scene.emit("home")
	_back = back_to
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, dim)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.theme = UiKit.theme()
	shade.gui_input.connect(_beside)
	add_child(shade)
	_root = shade
	var row := UiKit.hbox(0)
	row.anchor_bottom = 1.0
	shade.add_child(row)
	var panel := PanelContainer.new()
	var slate := UiKit.box(UiKit.PANEL, 0)
	slate.content_margin_left = maxf(64.0, UiKit.safe_inset().x + 16.0)
	slate.content_margin_right = 48
	slate.content_margin_top = 36
	slate.content_margin_bottom = 28
	panel.add_theme_stylebox_override("panel", slate)
	row.add_child(panel)
	row.add_child(UiKit.Rail.new())
	var v := UiKit.vbox()
	if narrow:
		v.custom_minimum_size.x = 340
	panel.add_child(v)
	_fit.call_deferred(row, slate)
	var head := UiKit.hbox(40)
	v.add_child(head)
	var l := UiKit.label(title, 54, UiKit.IVORY, UiKit.TITLE)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(l)
	if back != "":
		var b := UiKit.button(back, back_to, 110, 46)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(b)
	return v


## Shrinks a screen that is higher or wider than the display (a phone), and no more than
## it takes. `slate`: its panel, which must stay clear of the notch all the same.
func _fit(c: Control, slate: StyleBoxFlat = null) -> void:
	if not is_instance_valid(c) or not c.is_inside_tree():
		return
	var room := c.get_viewport_rect().size
	var edge := 0.0 if slate else 20.0   # a sheet has its own margins
	room.y -= 2.0 * edge
	var need := c.get_combined_minimum_size()
	var s := minf(room.y / maxf(need.y, 1.0), room.x / maxf(need.x, 1.0))
	if s >= 1.0:
		return
	if slate:
		slate.content_margin_left = maxf(64.0, UiKit.safe_inset().x / s + 16.0)
		s = minf(s, room.x / c.get_combined_minimum_size().x)
	c.anchor_right = 0.0
	c.anchor_bottom = 0.0
	c.scale = Vector2(s, s)
	c.position.y = edge
	c.size = Vector2(c.get_combined_minimum_size().x, room.y / s)


func _heading(text: String) -> Label:
	return UiKit.label(text, 24, UiKit.IVORY, UiKit.HEAD)


## A line of a list that is one button: name, what it is, and a word on the right.
func _line(title: String, about: String, state: String, color: Color, act: Callable, w: int, h: int) -> Button:
	var b := UiKit.button("", act, w, h, "Row")
	var row := UiKit.hbox(16)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 12
	row.offset_right = -12
	b.add_child(row)
	var col := UiKit.vbox(0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	col.add_child(UiKit.label(title, 25, UiKit.IVORY, UiKit.HEAD))
	var l := UiKit.label(about, 16, UiKit.DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_constant_override("line_spacing", -2)
	col.add_child(l)
	var s := UiKit.label(state, 23, color, UiKit.HEAD)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	for c: Control in [row, col]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


func _gap(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


func _row(v: Container, title: String, c: Control) -> void:
	var h := UiKit.hbox(14)
	var l := UiKit.label(title, 20)
	l.custom_minimum_size.x = 150
	h.add_child(l)
	h.add_child(c)
	v.add_child(h)


## Which game, how far, and how the balls are racked. `again` draws the screen anew: each game has its own rows.
func _game_rows(v: Container, again: Callable) -> void:
	_choice(v, "Thể thức", "match/game", [["nine", "9 bi"], ["den", "Đánh đền 3-6-9"], ["ten", "10 bi"], ["eight", "8 bi"]], again)
	if GameSettings.read("match/game") == "den":
		_choice(v, "Đánh tới", "match/points", Den369.TARGETS.map(func(n): return [n, "%d điểm" % n]))
		_choice(v, "Bi 9 ăn", "match/nine", Den369.NINES.map(func(n): return [n, "%d điểm" % n]))
		_choice(v, "Lỗi mà rơi bi 9", "match/strict", [[false, "Đặt lại bi 9"], [true, "Thua ván, đền bi 9"]])
	else:
		_choice(v, "Đua tới", "match/race", RACES.map(func(n): return [n, "%d ván" % n]))
	if GameSettings.read("match/game") in ["nine", "den"]:
		_rack_row(v)
	var about: String = {
		"den": "Bi 3 ăn 1 điểm, bi 6 ăn 2. Phạm lỗi mà rơi bi 3, 6 thì đối thủ được điểm.",
		"ten": "Đánh từ bi nhỏ, bi 10 vào cuối cùng là thắng. Bi vào thẳng thì khỏi gọi,\nđánh băng hay bi đẩy bi thì bấm Gọi lỗ trước.",
		"eight": "Bi trơn hoặc bi sọc, hết bi của mình rồi mới đánh bi 8. Ăn rùa vẫn tính,\nriêng bi 8 phải vào thẳng hoặc đúng lỗ đã gọi.",
	}.get(GameSettings.read("match/game"), "")
	if about != "":
		v.add_child(UiKit.label(about, 18, UiKit.DIM))


## What those rows say (MatchFlow.play_as).
static func chosen_game() -> Dictionary:
	var den: bool = GameSettings.read("match/game") == "den"
	return {"game": GameSettings.read("match/game"), "race": GameSettings.read("match/points" if den else "match/race"),
		"nine": GameSettings.read("match/nine"), "strict": GameSettings.read("match/strict")}


func _rack_row(v: Container) -> void:
	_choice(v, "Xếp bi", "match/rack", [["low", "Thấp: bi 1 trên chấm"], ["high", "Cao: bi 9 trên chấm"]])


## Buttons of which one is on, bound to a setting. `options` = [[value, text], ...].
func _choice(v: Container, title: String, key: String, options: Array, then := Callable()) -> void:
	var track := PanelContainer.new()
	UiKit.segments(track, options, GameSettings.read(key), func(value):
		GameSettings.write(key, value)
		settings_changed.emit()
		if then.is_valid():
			then.call(), 84)
	_row(v, title, track)


func _slider(v: Container, title: String, key: String, lo: float, hi: float, step: float, fmt: String, mul: float) -> void:
	var h := UiKit.hbox(16)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = GameSettings.read(key)
	s.custom_minimum_size = Vector2(340, 44)
	s.focus_mode = Control.FOCUS_NONE
	var val := UiKit.label(fmt % (s.value * mul), 22, UiKit.IVORY, UiKit.HEAD)
	val.custom_minimum_size.x = 56
	s.value_changed.connect(func(x):
		val.text = fmt % (x * mul)
		GameSettings.write(key, x)
		settings_changed.emit())
	h.add_child(s)
	h.add_child(val)
	_row(v, title, h)
