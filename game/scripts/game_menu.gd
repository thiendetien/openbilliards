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
signal online(what: String, code: String)   # "host" or "join" a room, a "table" of a hall, "seek" a ranked match, or "cancel" (online.gd)
var filmed := func() -> bool: return false     # the opening film covers the table
signal scene(reel: String)          # what the camera does behind this screen (intro.gd)

const RACES := [3, 5, 7, 9]
const MAKER := "thiendetien"       # as it stands on the page "Giới thiệu"
# which photograph is behind a page (MenuGround.PICTURES), by its tab or its name
const BEHIND := {"home": "play", "cues": "shop", "settings": "settings", "Cửa hàng cơ": "shop",
	"Chơi online": "online", "Đánh rank": "online", "Đang tìm đối thủ": "online", "Đã có đối thủ": "online", "Phòng có mã": "online", "Giải đấu": "cups"}

var in_match := false
var account := Account.new()
var stranger := {}                 # {id, name}: who I am playing in an open room, else empty
var ranked := false                # the match online counts: who leaves it has lost
var _told := Callable()            # the page after a ranked match waits for what it was worth
var hall := ""                     # the one that goes with this page and its match; "": the player's own choice
var _tab := "play"                # the settings page last looked at
var _root: Control
var _pane: Control                  # the hole in the page the table shows through
var _back := Callable()             # what Esc / "Quay lại" does on this screen
var _asking: Control                # the question whether to leave the game
var _pressed := Vector2.INF         # where the finger came down beside the sheet


func _init() -> void:
	layer = 10
	account.free = func() -> bool: return is_open() and not in_match
	account.changed.connect(func():
		if _on("door"):
			if account.state == Account.IN and (account.saved_at() != "" or account.trouble != ""):
				home()
			else:
				door()
		elif account.state == Account.OUT and not in_match and (_on("account") or _on("home") or _on("rank")):
			home()
		elif _on("account"):
			settings(home))
	account.arrived.connect(func():
		if not ClothPicker.unlocked(ClothPicker.index_of(GameSettings.read("table/cloth"))):
			cloth_picked.emit(0)
		settings_changed.emit()
		if _on("home"): home())
	add_child(account)


## Back at the game: has anything been opened or closed meanwhile (switches.gd)?
func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED] and _on("home"):
		if _root.get_meta("rank_open", false) != Switches.rank_open():      # (its hour has come)
			_switched.call_deferred()
		Switches.ask(self, _switched)


func _switched() -> void:
	if _on("home") and not is_instance_valid(_asking):
		home()


## Is this page (its "page" mark) the one on the screen?
func _on(page: String) -> bool:
	return _root != null and _root.get_meta("page", "") == page


func is_open() -> bool:
	return _root != null


func close() -> void:
	if _root:
		_root.queue_free()
		_root = null
		_pane = null
		get_viewport().disable_3d = false


func back() -> void:
	if is_instance_valid(_asking):
		_asking.queue_free()
		_asking = null
	elif _back.is_valid():
		_back.call()
	elif (_on("home") or _on("door")) and not GameSettings.mobile():
		ask_quit()


## Over the page: nobody leaves by a slip of the mouse. Esc or a click beside it: stay.
func ask_quit() -> void:
	if is_instance_valid(_asking):
		return
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
			back())
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var v := UiKit.vbox(22)
	panel.add_child(v)
	var l := UiKit.label("Thoát game?", 44, UiKit.IVORY, UiKit.LOUD)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var row := UiKit.hbox(14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(UiKit.primary("Ở lại", back, 190))
	row.add_child(UiKit.button("Thoát", func(): get_tree().quit(), 190, 62))
	v.add_child(row)
	_asking = shade
	_root.add_child(shade)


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
	if account.state != Account.IN:
		door()
		return
	account.look()
	Switches.ask(self, _switched)
	if account.nameless():
		naming(home)
		return
	var v := _page("Bida Sim", Callable(), "home")
	if Switches.news() != "":
		var news := UiKit.label(Switches.news(), 21, UiKit.GOLD, UiKit.HEAD)
		news.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS      # (one line: wrapped, it would push the page apart)
		v.add_child(news)
	var rows := _rest(v, 8)
	var top := UiKit.hbox(8)
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top.size_flags_stretch_ratio = 1.9
	rows.add_child(top)
	var game: String = Lang.t(MatchFlow.GAMES[GameSettings.read("match/game")]["name"]).to_lower()
	var stands := account.ranked()
	var climb := MenuTile.new("Đánh rank", "Gặp người ngang trình, thắng thì lên hạng", "res://assets/menu/rank.webp", rank)
	climb.focus = Vector2(0.5, 0.55)
	climb.badge = Rank.badge(Rank.tier(stands["points"])) if Rank.placed(stands) else null
	climb.fact = Rank.line(stands)
	if not Switches.has_rank():
		climb.disabled = true
		climb.badge = null
		climb.fact = Lang.t("Sắp mở")
	elif not Switches.rank_open():
		climb.fact = Switches.rank_hours()
	var side := UiKit.vbox(8)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var net := MenuTile.new("Chơi online", "Với bạn bè hoặc người lạ", "res://assets/menu/online.webp", friends)
	net.focus = Vector2(0.7, 0.3)
	if Switches.shut():
		for t: MenuTile in [net, climb]:
			if not t.disabled:
				t.disabled = true
				t.fact = Lang.t("Đang bảo trì")
	_root.set_meta("rank_open", Switches.rank_open())
	var first := climb if Switches.rank_open() else net      # the large one: where people are to be met now
	var second := net if first == climb else climb
	first.size_flags_stretch_ratio = 1.65
	top.add_child(first.arrive(0.0))
	top.add_child(side)
	side.add_child(second.arrive(0.05))
	var ai := MenuTile.new("Đấu với máy", Lang.t("Trình độ %s, %s, %s") % [Lang.t(AiPlayer.NAMES[GameSettings.read("match/ai_level") - 1]).to_lower(), game, _length()],
		"res://assets/menu/versus.webp", versus)
	ai.focus = Vector2(0.6, 0.45)
	side.add_child(ai.arrive(0.10))
	var won := 0
	for i in Cup.CUPS.size():
		won += int(Cup.wins(i) > 0)
	var on: Array = range(Cup.CUPS.size()).filter(Cup.under_way)
	var cup := MenuTile.new("Giải đấu", "", "res://assets/menu/cup.webp", cups)
	cup.focus = Vector2(0.95, 0.5)
	cup.calm = true
	cup.fact = "%s: %s" % [Lang.t(Cup.CUPS[on[0]]["name"]), Lang.t(Cup.ROUNDS[Cup.run_of(on[0])["round"]]).to_lower()] if on.size() == 1 else Lang.t("%d / %d cúp") % [won, Cup.CUPS.size()]
	var low := UiKit.hbox(8)
	low.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(low)
	low.add_child(cup.arrive(0.15))
	var done := Practice.DRILLS.filter(func(d): return Practice.best(d["id"]) > 0).size()
	var drill := MenuTile.new("Luyện tập", "Đánh tự do, thế bi, hai người một máy", "res://assets/menu/free.webp", practice)
	drill.fact = Lang.t("%d / %d thế bi") % [done, Practice.DRILLS.size()]
	drill.focus = Vector2(0.56, 0.45)
	low.add_child(drill.arrive(0.20))
	var shop := MenuTile.new("Cửa hàng", "Cơ của bạn và cơ mới", "res://assets/menu/shop.webp", cues.bind(home))
	shop.focus = Vector2(0.55, 0.42)
	low.add_child(shop.arrive(0.25))
	first.big = 66
	for t: MenuTile in [second, ai]:
		t.big = 32 if UiKit.phone() else 38
	for t: MenuTile in low.get_children():
		t.big = 30 if UiKit.phone() else 34


## How long a game is, as it is set.
static func _length() -> String:
	return Lang.t("tới %d điểm") % GameSettings.read("match/points") if GameSettings.read("match/game") == "den" else Lang.t("đua %d ván") % GameSettings.read("match/race")


func versus() -> void:
	var rival := OptionTile.new("Trình độ máy", "match/ai_level", range(1, 6).map(func(n): return [n, Lang.t(AiPlayer.NAMES[n - 1])]))
	rival.locked = Packs.for_level
	_setup("Đấu với máy", home, [rival], versus, "Vào bàn", func():
		var level: int = GameSettings.read("match/ai_level")
		play.emit({
			"mode": "ai",
			"names": [GameSettings.read("match/name1"), Lang.t("Máy (%s)") % Lang.t(AiPlayer.NAMES[level - 1]).to_lower()],
			"ai": [0, level],
		}.merged(chosen_game())))


## Where the balls are in the picture of each game (tools/blender/stills.py prints them), in shares of it.
const BALLS := {
	"nine": Rect2(0.35, 0.27, 0.33, 0.37),
	"den": Rect2(0.27, 0.36, 0.46, 0.27),
	"ten": Rect2(0.37, 0.25, 0.42, 0.37),
	"eight": Rect2(0.36, 0.27, 0.44, 0.36),
}


## The page before a match: which game and how, `more` what else there is to set, and beside
## it the table itself, in the hall and the cloth of the moment. `again` draws it anew: each
## game has its own settings.
func _setup(title: String, from: Callable, more: Array, again: Callable, go: String, act: Callable) -> void:
	in_match = false
	var v := _page(title, from, "", true)
	settings_changed.emit()             # (a cup may have left the table in its own hall)
	var cols := UiKit.hbox(20)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	var left := _column(cols, 1.0)
	var game: String = GameSettings.read("match/game")
	var kind := OptionTile.new("Thể thức", "match/game", [["nine", "9 bi"], ["den", "Đánh đền 3-6-9"], ["ten", "10 bi"], ["eight", "8 bi"]], {
		"nine": Lang.t("Đánh từ bi nhỏ, bi 9 vào lỗ là thắng ván."),
		"den": Lang.t("Bi 3 ăn 1 điểm, bi 6 ăn 2, phạm lỗi thì đền. Cộng bi hay đánh băng thì bấm Gọi lỗ trước."),
		"ten": Lang.t("Bi 10 vào cuối cùng là thắng. Đánh băng hay bi đẩy bi thì bấm Gọi lỗ trước."),
		"eight": Lang.t("Bi trơn hoặc bi sọc, hết bi mình rồi đánh bi 8. Ăn rùa vẫn tính, trừ bi 8."),
	}[game], "res://assets/menu/%s.webp" % game)
	kind.balls = BALLS[game]
	kind.locked = Packs.for_game
	kind.chosen.connect(again, CONNECT_DEFERRED)       # (it is thrown away by this)
	left.add_child(kind)
	var tiles := []
	if game == "den":
		tiles.append(OptionTile.new("Đánh tới", "match/points", Den369.TARGETS.map(func(n): return [n, Lang.t("%d điểm") % n])))
	else:
		tiles.append(OptionTile.new("Đua tới", "match/race", RACES.map(func(n): return [n, Lang.t("%d ván") % n])))
	tiles = more + tiles if more.size() > 1 and not more[0] is OptionTile else tiles + more
	if game == "den":
		tiles.append(OptionTile.new("Bi 9 ăn", "match/nine", Den369.NINES.map(func(n): return [n, Lang.t("%d điểm") % n])))
		tiles.append(OptionTile.new("Lỗi mà rơi bi 9", "match/strict", [[false, "Đặt lại bi 9"], [true, "Thua ván"]]))
		tiles.append(OptionTile.new("Ăn rùa bi 3, 6, 9", "match/lift", [[true, "Nhặt lên"], [false, "Tính điểm"]]))
	for i in range(0, tiles.size(), 2):
		var row := UiKit.hbox(10)
		row.custom_minimum_size.y = 104
		left.add_child(row)
		for c in tiles.slice(i, i + 2):
			row.add_child(c)
			if c is OptionTile:
				c.chosen.connect(settings_changed.emit)
	var right := _column(cols, 1.0)
	_look_at_table(right)
	var where := UiKit.hbox(10)
	right.add_child(where)
	var room_ := OptionTile.new("Phòng", "table/hall", ClothPicker.HALLS.keys().map(func(id): return [id, ClothPicker.HALLS[id]]), "", "")
	room_.locked = Packs.for_hall
	room_.chosen.connect(settings_changed.emit)
	where.add_child(room_)
	var mine := range(ClothPicker.COLORS.size()).filter(ClothPicker.unlocked)
	var cloth := OptionTile.new("Màu nỉ", "table/cloth", mine.map(func(i): return [ClothPicker.COLORS[i][0], Lang.t(ClothPicker.COLORS[i][1])]), "", "")
	cloth.paint(mine.map(func(i): return ClothPicker.shown(i)))
	cloth.chosen.connect(func(): cloth_picked.emit(ClothPicker.load_choice()))
	where.add_child(cloth)
	var need := func() -> String: return Packs.most(([room_, kind] + more.filter(func(c): return c is OptionTile and c.locked.is_valid())).map(func(c: OptionTile): return c.locked.call(c.value())))
	var start := _gate(go, need, again, act)
	for c: Control in [room_] + more:
		if c is OptionTile:
			c.chosen.connect(start.get_meta("look"))
	right.add_child(start)


## The button a game begins with. When it takes a pack (`need`) it says so, and leads there; `again` is the
## way back. Its "look" is to be called when something has been set.
func _gate(text: String, need: Callable, again: Callable, act: Callable) -> Button:
	var b := UiKit.primary(text, func():
		var which: String = need.call()
		if which == "":
			act.call()
		else:
			packs(again, which))
	var look := func():
		b.text = Lang.t(text) if need.call() == "" else Lang.t("Mở bằng gói %s") % Packs.name_of(need.call())
	b.set_meta("look", look)
	look.call()
	return b


## A hole in the page: behind it is the real table (window()).
func _look_at_table(v: Container) -> void:
	var hole := Control.new()
	hole.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hole.custom_minimum_size.y = 150
	hole.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(hole)
	_pane = hole


## Where on the screen that hole is, in shares of it; no area: there is none (main.gd aims the camera).
func window() -> Rect2:
	if _root == null or not is_instance_valid(_pane) or not _pane.is_inside_tree():
		return Rect2()
	var s := get_viewport().get_visible_rect().size
	var r := _pane.get_global_transform() * Rect2(Vector2.ZERO, _pane.size)
	return Rect2(r.position / s, r.size / s)


func _process(_delta: float) -> void:
	var w := window()
	# a page without a window hides all of the table: spare the GPU
	get_viewport().disable_3d = filmed.call() or _root != null and (not in_match or _root.has_meta("page")) and not w.has_area()
	if w.has_area():
		(_root as MenuGround).open(Vector4(w.position.x, w.position.y, w.size.x, w.size.y) * Vector4(_root.size.x, _root.size.y, _root.size.x, _root.size.y))


## The last step before a game that has nothing else to set: the table as it stands, under it
## the halls and the cloths. A game that comes with its hall (`cfg`) leaves only the cloth.
func choose_table(cfg: Dictionary, from: Callable) -> void:
	in_match = false
	var given: String = cfg.get("hall", "")
	var v := _rest(_page("Chọn nỉ" if given != "" else "Chọn bàn", from, "", true), 14)
	hall = given
	settings_changed.emit()
	_look_at_table(v)
	var where := given if given != "" else GameSettings.read("table/hall") as String
	var words := _caption(_pane, ClothPicker.HALLS[where],
		Lang.t("%s, gặp %s, đua %d ván") % [Lang.t(Cup.ROUNDS[Cup.current()["round"]]), cfg["names"][1], cfg["race"]] if given != "" else "")
	var go := _gate("Vào bàn", func() -> String:
		return Packs.most([Packs.for_game(cfg.get("game", Packs.FREE_GAME)), Packs.for_hall(GameSettings.read("table/hall")) if given == "" else ""]), choose_table.bind(cfg, from), func(): play.emit(cfg))
	if given == "":
		var row := UiKit.hbox(12)
		v.add_child(row)
		var halls := {}
		for id: String in ClothPicker.HALLS:
			var b := MenuTile.new(ClothPicker.HALLS[id], "", "res://assets/halls/%s.webp" % id, func():
				GameSettings.write("table/hall", id)
				for k: String in halls:
					halls[k].chosen = k == id
				words.text = ClothPicker.HALLS[id]
				go.get_meta("look").call()
				settings_changed.emit())
			b.locked = Packs.for_hall(id) != ""
			b.big = 24
			b.custom_minimum_size.y = 104
			b.size_flags_vertical = Control.SIZE_FILL
			b.chosen = where == id
			halls[id] = b
			row.add_child(b)
	var foot := UiKit.hbox(20)
	v.add_child(foot)
	var left := _column(foot, 1.0)
	left.add_theme_constant_override("separation", 8)
	_cloths(left, ClothPicker.COLORS.size(), Vector2(58, 60))
	go.custom_minimum_size = Vector2(270, 60)
	go.size_flags_horizontal = Control.SIZE_FILL
	go.size_flags_vertical = Control.SIZE_SHRINK_END
	foot.add_child(go)


## The colours, and above them the name of the one in use, or how to get the one pressed.
func _cloths(v: Container, across: int, cell: Vector2) -> void:
	var cloth := _heading("")
	v.add_child(cloth)
	var pick := ClothPicker.new()
	pick.across = across
	pick.cell = cell
	v.add_child(pick)
	var pick_out := func(i: int):
		pick.select(i)
		cloth.text = Lang.t("Màu nỉ: ") + Lang.t(ClothPicker.COLORS[i][1]).to_lower()
	pick_out.call(ClothPicker.load_choice())
	pick.picked.connect(func(i):
		pick_out.call(i)
		cloth_picked.emit(i))
	var asked := [-1]                    # the one that a second press buys
	pick.refused.connect(func(i):
		var id: String = ClothPicker.COLORS[i][0]
		var name_ := Lang.t(ClothPicker.COLORS[i][1])
		var cost := Wallet.price("cloth", id)
		if cost == 0:
			cloth.text = Lang.t("%s: thắng %s để mở") % [name_, Lang.t(Cup.CUPS[Cup.giving("cloth", id)]["name"])]
		elif Wallet.coins() < cost:
			cloth.text = Lang.t("%s: %d xu, bạn có %s") % [name_, cost, Wallet.number(Wallet.coins())]
		elif asked[0] != i:
			asked[0] = i
			cloth.text = Lang.t("%s: %d xu, bấm lần nữa để mua") % [name_, cost]
		elif Wallet.buy("cloth", id):
			pick.picked.emit(i))


## Words in the lower left corner of the window; gives back the first line.
func _caption(on: Control, title: String, about: String) -> Label:
	var shade := func():
		Slant.band(on.get_canvas_item(), Rect2(Vector2.ZERO, on.size), on.size.y - 130.0, on.size.y, Color(0.02, 0.05, 0.08, 0.0), Color(0.02, 0.05, 0.08, 0.80))
	on.draw.connect(shade)
	var box := UiKit.vbox(0)
	box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_left = 22
	box.offset_bottom = -12
	on.add_child(box)
	var l := UiKit.label(title, 38, UiKit.IVORY, UiKit.LOUD)
	box.add_child(l)
	if about != "":
		box.add_child(UiKit.label(about, 21, UiKit.IVORY))
	return l


func hotseat() -> void:
	_setup("Hai người một máy", practice, [_name_tile("Người thứ nhất", true), _name_tile("Người thứ hai", false)], hotseat, "Vào bàn", func():
		play.emit({"mode": "hotseat", "names": [GameSettings.read("match/name1"), GameSettings.read("match/name2")]}.merged(chosen_game())))


## `mine`: the player's own name, which stays as it is.
func _name_tile(title: String, mine: bool) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", Slant.Box.new(Slant.GLASS, Slant.GLASS_LOW, 18).flat())
	var col := UiKit.vbox(5)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(col)
	col.add_child(UiKit.label(title, 21, UiKit.IVORY, UiKit.HEAD))
	if mine:
		var l := UiKit.label(GameSettings.read(Nick.KEY), 26, UiKit.GOLD, UiKit.HEAD)
		l.custom_minimum_size.y = 50 if UiKit.touch else 44
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		col.add_child(l)
		return p
	var e := Nick.field(GameSettings.read("match/name2") if Nick.clean(GameSettings.read("match/name2")) == GameSettings.read("match/name2") else "")
	e.placeholder_text = Lang.t(GameSettings.DEFAULTS["match/name2"])
	e.text_changed.connect(func(_t): GameSettings.write("match/name2", e.text if e.text != "" else GameSettings.DEFAULTS["match/name2"]))
	col.add_child(e)
	return p


## The name others see, asked for once: the first time one is signed in, or else the first time
## one goes to play online. `back`: where one can go instead, if anywhere.
func naming(then: Callable, back := Callable()) -> void:
	in_match = false
	var v := _screen("Chọn tên của bạn", back, 0.35, false, "Quay lại", "about")
	var say := func(text: String, size: int, color: Color) -> Label:
		var l := UiKit.label(text, size, color)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 600
		v.add_child(l)
		return l
	say.call(Lang.t("Người chơi khác thấy tên này khi chơi online. Chỉ chọn một lần, sau này không đổi được."), 22, UiKit.IVORY)
	var e := Nick.field()
	e.placeholder_text = "a-z, 0-9"
	e.custom_minimum_size = Vector2(420, 60)
	e.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	e.add_theme_font_size_override("font_size", 32)
	v.add_child(e)
	var hint: Label = say.call(Lang.t("Tên %s có người dùng rồi, chọn tên khác nhé.") % account.refused if account.refused != "" \
		else Lang.t("Chữ a-z và số 0-9, từ %d tới %d ký tự.") % [Nick.LEAST, Nick.MOST], 19, UiKit.DIM)
	if account.state != Account.IN:
		say.call(Lang.t("Chưa đăng nhập thì sau tên có thêm bốn số, kiểu teo99#4821. Đăng nhập thì tên là của riêng bạn."), 19, UiKit.DIM)
	var sure := [false]
	var go := UiKit.primary("Lấy tên này", Callable(), 420)
	go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	go.disabled = true
	v.add_child(go)
	e.text_changed.connect(func(_t):
		sure[0] = false
		go.text = Lang.t("Lấy tên này")
		go.disabled = not (Nick.ok(e.text) and Nick.decent(e.text))
		hint.text = Lang.t("Tên này không dùng được, chọn tên khác nhé.") if Nick.ok(e.text) and not Nick.decent(e.text) else Lang.t("Chữ a-z và số 0-9, từ %d tới %d ký tự.") % [Nick.LEAST, Nick.MOST])
	var take := func():
		if go.disabled:
			return
		if not sure[0]:
			sure[0] = true
			go.text = Lang.t("Bấm lần nữa để lấy tên %s") % e.text
			return
		if account.state != Account.IN:
			GameSettings.write(Nick.KEY, e.text)
			then.call()
			return
		go.disabled = true
		e.editable = false
		hint.text = Lang.t("Đang hỏi máy chủ…")
		account.call_me(e.text, func(why: String):
			if not is_instance_valid(e) or e.is_queued_for_deletion():
				return
			if why == "":
				then.call()
				return
			sure[0] = false
			go.text = Lang.t("Lấy tên này")
			go.disabled = account.refused == e.text
			e.editable = true
			hint.text = why)
	go.pressed.connect(take)
	e.text_submitted.connect(func(_t): take.call())
	e.grab_focus.call_deferred()


## Somebody on their own device: the halls, where one sits down at a table. `error`: why it did
## not work a moment ago.
func friends(error := "") -> void:
	in_match = false
	if Nick.mine() == "":
		naming(friends, home)
		return
	GameSettings.write("online/secs", Online.wanted_secs())
	var v := _page("Chơi online", home)
	if error != "":
		v.add_child(UiKit.label(error, 21, Color("ff7a66")))
	var halls := TableHall.new()
	var head := UiKit.hbox(14)
	v.add_child(head)
	var tabs := PanelContainer.new()
	UiKit.segments(tabs, TableHall.NAMES.keys().map(func(h): return [h, Lang.t(TableHall.NAMES[h])]), TableHall.hall, halls.go_to, 190, 50)
	tabs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(tabs)
	head.add_spacer(false)
	head.add_child(_plate([UiKit.label("Tên bạn", 20, UiKit.IVORY, UiKit.HEAD), UiKit.label(Nick.mine(), 23, UiKit.GOLD, UiKit.HEAD)], 50))
	head.add_child(UiKit.button("Phòng có mã", by_code, 170))
	head.add_child(UiKit.primary("Chơi ngay", halls.play_now, 190))
	halls.beside = _turns()
	v.add_child(halls)
	halls.sit.connect(func(code): _if_left(friends, func(): online.emit("join", code)))
	halls.take.connect(func(hall_, n):
		if hall_ == "club" and not Packs.open("table"):
			packs(friends, "table", Lang.t("Ngồi trước ở Sảnh Câu lạc bộ thì cần gói này. Ngồi vào bàn đang chờ người thì không cần."))
			return
		_if_left(friends, func(): online.emit("table", "%s/%d" % [hall_, n])))


## Words on a grey plate: what is behind them changes, and may be as bright as they are.
func _plate(words: Array, high: int) -> PanelContainer:
	var plate := PanelContainer.new()
	var box := Slant.Box.new(Color(0.20, 0.23, 0.28, 0.92), Color(0.15, 0.18, 0.22, 0.92), 16)
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	plate.add_theme_stylebox_override("panel", box.framed(Color("8b939f")) if high > 40 else box)
	plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plate.custom_minimum_size.y = high
	var row := UiKit.hbox(10)
	plate.add_child(row)
	for l: Label in words:
		row.add_child(l)
	return plate


## Goes on to play online, or to the packs when today's free matches are used up.
func _if_left(back_to: Callable, act: Callable) -> void:
	var r := account.ranked()
	if Packs.on_sale() and r.get("limit", 0) > 0 and r.get("left", -1) == 0:
		packs(back_to, "table", Lang.t("Hôm nay hết trận miễn phí, mai lại có. Có gói thì đánh bao nhiêu cũng được."))
	else:
		act.call()


## How many matches online are left today; nothing for who has no limit. The server is asked anew each time.
func _turns() -> Control:
	var l := UiKit.label("", 20, UiKit.GOLD, UiKit.HEAD)
	var plate := _plate([l], 30)
	var show_ := func(r: Dictionary):
		var most: int = r.get("limit", 0)
		var left: int = r.get("left", -1)
		plate.visible = most > 0 and left >= 0
		l.text = Lang.t("Hôm nay hết trận miễn phí") if left == 0 else Lang.t("Còn %d / %d trận miễn phí hôm nay") % [left, most]
		l.add_theme_color_override("font_color", Color("ff7a66") if left == 0 else UiKit.GOLD)
	show_.call(account.ranked())
	account.ask_rank(func(good: bool):
		if good and is_instance_valid(l) and not l.is_queued_for_deletion():
			show_.call(account.ranked()))
	return plate


# ---- ranked -----------------------------------------------------------------------
## How one stands, and the way into a ranked match. `error`: why there was none a moment ago.
func rank(error := "") -> void:
	in_match = false
	if Nick.mine() == "":
		naming(rank, home)
		return
	var v := _page("Đánh rank", home)
	_root.set_meta("page", "rank")
	var now := account.ranked()
	var row := UiKit.hbox(14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(row)
	var view := Rank.View.new(now)
	_glass(row, 1.45).add_child(view)
	var right := UiKit.vbox(10)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	_glass(row, 1.0).add_child(right)
	right.add_child(UiKit.label("9 bi, đua 3 ván, mỗi cú 30 giây", 27, UiKit.IVORY, UiKit.HEAD))
	for t in ["Cơ nào cũng đánh như nhau, hơn thua ở tay.", "Bỏ trận là thua."]:
		var l := UiKit.label(t, 20, UiKit.DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 280
		right.add_child(l)
	var hint := UiKit.label(error, 20, Color("ff7a66"))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 280
	hint.visible = error != ""
	right.add_child(hint)
	if Switches.rank_hours() != "" and error == "":
		right.add_child(UiKit.label(Switches.rank_hours() + Lang.t(", giờ Việt Nam"), 20, UiKit.GOLD))
	right.add_child(_gap(6))
	right.add_child(UiKit.primary("Tìm trận", func(): _if_left(rank, func(): online.emit("seek", ""))))
	var day := UiKit.label("", 18, UiKit.DIM)
	day.visible = false
	right.add_child(day)
	right.add_child(UiKit.button("Bảng xếp hạng", best_players))
	var season := UiKit.label(Rank.season_line(now), 18, UiKit.DIM)
	season.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	season.custom_minimum_size.x = 280
	season.visible = season.text != ""
	right.add_child(season)
	var road := Rank.Road.new(now)
	v.add_child(road)
	var show_day := func(r: Dictionary):
		day.visible = r.get("limit", 0) > 0 and r.get("left", -1) >= 0
		day.text = Lang.t("Còn %d / %d trận miễn phí hôm nay") % [r.get("left", 0), r.get("limit", 0)]
	show_day.call(now)
	account.ask_rank(func(good: bool):
		if not is_instance_valid(view) or view.is_queued_for_deletion():
			return
		if good:
			view.show_(account.ranked())
			road.show_(account.ranked())
			show_day.call(account.ranked())
			season.text = Rank.season_line(account.ranked())
			season.visible = season.text != ""
		elif error == "":
			hint.text = Lang.t("Chưa kết nối được máy chủ, kiểm tra mạng rồi thử lại.")
			hint.visible = true)


## The hundred best of this season.
func best_players() -> void:
	var v := _page("Bảng xếp hạng", rank)
	var card := PanelContainer.new()
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Slant.Box.new(Slant.GLASS, Slant.GLASS_LOW, 12).flat())
	v.add_child(card)
	var says := UiKit.label("Đang hỏi máy chủ…", 22, UiKit.DIM)
	says.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(says)
	account.ask_top(func(top: Dictionary):
		if not is_instance_valid(card) or card.is_queued_for_deletion():
			return
		if top.is_empty() or top["all"].is_empty():
			says.text = Lang.t("Chưa kết nối được máy chủ, kiểm tra mạng rồi thử lại.") if top.is_empty() else Lang.t("Mùa này chưa ai có hạng. Đánh đủ 5 trận rank là có tên ở đây.")
			return
		says.queue_free()
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		card.add_child(scroll)
		scroll.add_child(Rank.Top.new(top))
		if top["me"] > 4:                # (one's own line in the middle)
			await get_tree().process_frame
			if is_instance_valid(scroll):
				scroll.scroll_vertical = int(Rank.Top.HIGH * (top["me"] - 0.5) - scroll.size.y * 0.5))


func _glass(row: Container, ratio: float) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = ratio
	card.add_theme_stylebox_override("panel", Slant.Box.new(Slant.GLASS, Slant.GLASS_LOW, 26).flat())
	row.add_child(card)
	return card


## `n`: so many are looking; 0: not known yet.
func seeking(n: int) -> void:
	var others: Label = _root.get_meta("others") if _root and _root.has_meta("others") else null
	if others == null:
		var v := _screen("Đang tìm đối thủ", func():
			online.emit("cancel", "")
			rank(), 0.35, true, Lang.t("Hủy"), "wait")
		v.add_child(Rank.Clock.new())
		others = UiKit.label("", 21, UiKit.IVORY)
		v.add_child(others)
		v.add_child(UiKit.label("Tìm người ngang trình trước, quá một phút thì gặp ai cũng được.", 19, UiKit.DIM))
		_root.set_meta("others", others)
	others.text = Lang.t("Đang nối máy chủ…") if n < 1 else Lang.t("Mới có mình bạn đang tìm") if n == 1 else Lang.t("%d người đang tìm") % n


## There is no way back from here: who does not come has lost.
func found() -> void:
	var v := _screen("Đã có đối thủ", Callable(), 0.35, true, "", "wait")
	v.add_child(UiKit.label("Đang vào bàn…", 24, UiKit.IVORY))
	UiSound.play("go")


## A ranked match is over. What it was worth comes a moment later: rank_told().
func rank_over(title: String, line: String, coins: Control) -> void:
	in_match = false
	var before := account.ranked()
	var v := _page(title, Callable())
	var row := UiKit.hbox(14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(row)
	var view := Rank.View.new(before)
	_glass(row, 1.45).add_child(view)
	var right := UiKit.vbox(12)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	_glass(row, 1.0).add_child(right)
	var l := UiKit.label(line, 24, UiKit.IVORY, UiKit.HEAD)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 280
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(l)
	if coins:
		right.add_child(coins)
	var hint := UiKit.label("Đang tính điểm…", 19, UiKit.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(hint)
	right.add_child(_gap(6))
	var again := UiKit.primary("Tìm trận tiếp", func(): _if_left(rank, func(): online.emit("seek", "")))
	again.disabled = true
	right.add_child(again)
	right.add_child(UiKit.button("Về menu chính", func(): quit_to_home.emit()))
	_root.set_meta("page", "worth")
	_told = func(what: Dictionary):
		again.disabled = false
		hint.visible = what.get("won") == null
		hint.text = Lang.t("Chưa nghe máy chủ báo điểm, xem lại ở trang Rank.") if what.is_empty() else Lang.t("Điểm giữ nguyên.")
		if what.get("won") != null:
			view.grow(what["rank"], what["before"])


func awaits_rank() -> bool:
	return _on("worth") and _told.is_valid()


## {} when nothing has been heard.
func rank_told(what: Dictionary) -> void:
	if awaits_rank():
		_told.call(what)
		_told = Callable()


## With somebody one knows: my own room, or the code of theirs.
func by_code() -> void:
	in_match = false
	var v := _page("Phòng có mã", friends)
	var cols := UiKit.hbox(20)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	var left := _column(cols, 1.25)
	var make := MenuTile.new("Tạo phòng", "Bạn nhận một mã năm số, gửi cho người muốn đánh cùng", "res://assets/menu/hotseat.webp", func():
		if Packs.open("table"):
			_if_left(by_code, new_room)
		else:
			packs(by_code, "table", Lang.t("Tạo phòng thì cần gói này. Vào phòng của bạn bè thì không cần.")))
	make.big = 40
	make.locked = not Packs.open("table")
	left.add_child(make)
	left.add_child(_turns())
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Slant.Box.new(Slant.GLASS, Slant.GLASS_LOW, 26).flat())
	cols.add_child(card)
	var right := UiKit.vbox(10)
	card.add_child(right)
	right.add_child(UiKit.label("Vào phòng của bạn bè", 34, UiKit.IVORY, UiKit.LOUD))
	var code := CodeSlots.new()
	right.add_child(code)
	var join := func():
		if code.full():
			_if_left(by_code, func(): online.emit("join", code.text))
	var go := UiKit.primary("Vào", join)
	var press := func(key: String):
		if key == "ok":
			join.call()
			return
		code.type(key)
		go.disabled = not code.full()
	for keys: Array in [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["⌫", "0", "ok"]]:    # (a phone's own keyboard would cover half the screen)
		var pad := UiKit.hbox(8)
		pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
		right.add_child(pad)
		for key: String in keys:
			var k := go if key == "ok" else UiKit.button("Xóa" if key == "⌫" else key, press.bind(key), 0, 52, "Key")
			k.custom_minimum_size = Vector2(60, 52)
			k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			k.size_flags_vertical = Control.SIZE_FILL
			if key.is_valid_int():
				k.add_theme_font_size_override("font_size", 36)
			pad.add_child(k)
	press.call("")
	_root.set_meta("digits", press)


## The code of a room as it is typed: a place for each digit, the next one lit.
class CodeSlots extends Control:
	const MOST := 5
	var text := ""

	func _init() -> void:
		custom_minimum_size.y = 64

	func full() -> bool:
		return text.length() == MOST

	func type(key: String) -> void:
		text = text.left(-1) if key == "⌫" else (text + key).left(MOST)
		queue_redraw()

	func _draw() -> void:
		var w := (size.x - 8.0 * (MOST - 1)) / MOST
		for i in MOST:
			var r := Rect2(i * (w + 8.0), 0, w, size.y)
			draw_style_box(Slant.Box.new(Color(0, 0, 0, 0.45)).flat().framed(UiKit.GOLD if i == text.length() else Color.TRANSPARENT), r)
			if i < text.length():
				draw_string(UiKit.LOUD, Vector2(r.position.x, size.y * 0.5 + 17.0), text[i], HORIZONTAL_ALIGNMENT_CENTER, w, 46, UiKit.GOLD)


func new_room() -> void:
	GameSettings.write("online/secs", Online.wanted_secs())
	_setup("Tạo phòng", by_code, [OptionTile.new("Thời gian mỗi cú", "online/secs", Online.CLOCKS), OptionTile.new("Thêm giờ mỗi ván", "online/exts", Online.EXTS)],
		new_room, Lang.t("Mở phòng"), func(): online.emit("host", ""))


## The code can be typed on a keyboard as well.
func _unhandled_key_input(ev: InputEvent) -> void:
	if _root == null or not _root.has_meta("digits") or not ev.pressed:
		return
	var c := char(ev.unicode)
	if ev.keycode == KEY_BACKSPACE:
		_root.get_meta("digits").call("⌫")
	elif ev.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_root.get_meta("digits").call("ok")
	elif c.is_valid_int():
		_root.get_meta("digits").call(c)


func dialling() -> void:
	var v := _room_screen("Đang kết nối")
	v.add_child(UiKit.label("Đang nối máy chủ…", 22, UiKit.DIM))


## My room is open: its code is all the friend needs. `guest`: I am in theirs, and they are away.
## `hall_`: it is for everybody, at table `n` there, and `rules` what is played at it.
func room(code: String, guest := false, hall_ := "", n := 0, rules := "") -> void:
	if guest:
		var w := _room_screen(Lang.t("Phòng %s") % code)
		w.add_child(UiKit.label("Người tạo phòng đang không mở game.\nHọ quay lại là bắt đầu.", 22, UiKit.DIM))
		return
	var copy := UiKit.button("Chép mã", Callable(), 320)
	copy.pressed.connect(func():
		DisplayServer.clipboard_set(code)
		copy.text = Lang.t("Đã chép"))
	if hall_ != "":
		var t := _room_screen(Lang.t("Bàn của bạn"))
		t.add_child(UiKit.label(Lang.t(TableHall.NAMES[hall_]), 24, UiKit.DIM, UiKit.HEAD))
		t.add_child(UiKit.label(Lang.t("Bàn %d") % n if n > 0 else "…", 96, UiKit.GOLD, UiKit.LOUD))
		t.add_child(UiKit.label(rules, 21, UiKit.IVORY))
		t.add_child(UiKit.label("Đang chờ người ngồi vào. Có người thì bấm Sẵn sàng là đánh.", 21, UiKit.IVORY))
		t.add_child(_gap(8))
		t.add_child(UiKit.label(Lang.t("Rủ bạn bè thì gửi mã %s") % code, 21, UiKit.DIM))
		t.add_child(copy)
		return
	var v := _room_screen("Phòng của bạn")
	v.add_child(UiKit.label("Đưa mã này cho bạn của bạn", 22, UiKit.DIM))
	v.add_child(UiKit.label(code, 128, UiKit.GOLD, UiKit.LOUD))
	v.add_child(copy)
	v.add_child(_gap(8))
	v.add_child(UiKit.label("Đang chờ người vào. Có người thì bấm Sẵn sàng là đánh.", 19, UiKit.DIM))


## Somebody has sat down: both say that they are there before the match begins. The host may send them away.
func duel(who: String, rules: String, host: bool) -> void:
	var v := _room_screen("Đã có đối thủ")
	v.add_child(UiKit.label(who, 54, UiKit.GOLD, UiKit.LOUD))
	v.add_child(UiKit.label(rules, 21, UiKit.IVORY))
	v.add_child(_gap(4))
	var told := UiKit.label("", 21, UiKit.DIM)
	v.add_child(told)
	var go := UiKit.primary("Sẵn sàng", func(): online.emit("agree", ""), 320)
	v.add_child(go)
	if host:
		v.add_child(UiKit.button("Mời ra, chờ người khác", func(): online.emit("out", ""), 320))
	_root.set_meta("duel", [told, go])
	UiSound.play("go")
	if not GameSettings.mobile() and not get_window().has_focus():
		get_window().request_attention()


func duel_told(mine: bool, theirs: bool, left: int) -> void:
	if _root == null or not _root.has_meta("duel"):
		return
	var parts: Array = _root.get_meta("duel")
	parts[0].text = Lang.t("Đối thủ đã sẵn sàng, còn chờ bạn: %d giây") % left if theirs else Lang.t("Đang chờ đối thủ sẵn sàng…") if mine else Lang.t("Bấm Sẵn sàng trong %d giây, không thì rời bàn") % left
	parts[1].disabled = mine


## Who I am playing, or have just played, in an open room.
func about_stranger(from: Callable) -> void:
	in_match = true
	var who := stranger.duplicate()
	var v := _screen(who["name"], from, 0.55)
	v.add_child(UiKit.label("Báo cáo với người làm game", 19, UiKit.DIM))
	for why: Array in Lobby.REASONS:
		var b := UiKit.button(why[1], Callable(), 320)
		b.pressed.connect(func():
			Lobby.report(self, who["id"], who["name"], why[0])
			b.text = Lang.t("Đã báo cáo")
			b.disabled = true)
		v.add_child(b)
	v.add_child(_gap(4))
	v.add_child(UiKit.label("Chặn rồi thì không gặp lại trong phòng công khai", 19, UiKit.DIM))
	var stop := UiKit.button("Đã chặn" if Lobby.blocked(who["id"]) else "Chặn người này", Callable(), 320)
	stop.disabled = Lobby.blocked(who["id"])
	stop.pressed.connect(func():
		Lobby.block(who["id"])
		stop.text = Lang.t("Đã chặn")
		stop.disabled = true)
	v.add_child(stop)


func _room_screen(title: String) -> VBoxContainer:
	var v := _screen(title, func():
		online.emit("cancel", "")
		friends(), 0.35, true, Lang.t("Hủy"), "wait")
	return v


func practice() -> void:
	in_match = false
	var v := _rest(_page("Luyện tập", home), 14)
	var top := UiKit.hbox(14)
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top.size_flags_stretch_ratio = 1.15
	v.add_child(top)
	var free := MenuTile.new("Đánh tự do", "Không luật, tự xếp bi, đánh lại được", "res://assets/menu/free.webp", func(): choose_table({"mode": "practice"}, practice))
	var solo := MenuTile.new("9 bi một mình", "Đủ luật, hết bàn càng ít lượt càng tốt", "res://assets/menu/solo.webp", func(): choose_table({"mode": "solo", "game": "nine"}, practice))
	var ten := MenuTile.new("10 bi một mình", "Phải gọi lỗ, bi 10 vào cuối cùng", "res://assets/menu/solo_ten.webp", func(): choose_table({"mode": "solo", "game": "ten"}, practice))
	var two := MenuTile.new("Hai người một máy", "Thay nhau đánh", "res://assets/menu/hotseat.webp", hotseat)
	for pair in [[solo, "solo/best"], [ten, "solo/best_ten"]]:
		var rec_solo: int = GameSettings.read(pair[1])
		pair[0].fact = Lang.t("Kỷ lục %d lượt") % rec_solo if rec_solo > 0 else ""
	ten.locked = Packs.for_game("ten") != ""
	for b: MenuTile in [free, solo, ten, two]:
		b.big = 29
		b.small = 16
		b.focus = Vector2(0.9, 0.45) if b == two else Vector2(0.6, 0.45)
		b.custom_minimum_size.y = 120
		top.add_child(b)
	var set_ := UiKit.hbox(14)        # (the two aids: aim_marks.gd)
	v.add_child(set_)
	for o: OptionTile in [OptionTile.new("Điểm chết trên bi", "practice/spot", [[false, "Tắt"], [true, "Bật"]]),
			OptionTile.new("Laser về lỗ", "practice/laser", [[false, "Tắt"], [true, "Bật"]])]:
		o.chosen.connect(settings_changed.emit)
		set_.add_child(o)
	var row := UiKit.hbox(14)         # four patterns, from easy to hard
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.size_flags_stretch_ratio = 1.15
	v.add_child(row)
	for d: Dictionary in Practice.DRILLS:
		var b := MenuTile.new(d["name"], d["about"], "res://assets/drills/%s.webp" % d["id"], func(): play.emit({"mode": "practice", "drill": d["id"]}))
		b.big = 29
		b.small = 16
		b.focus = Vector2(0.5, 0.5)
		b.note = "%d / %d" % [Practice.best(d["id"]), Practice.top_score(d)]
		b.custom_minimum_size.y = 120
		row.add_child(b)


## The cups. One that has not been won is only a black shape.
func cups() -> void:
	in_match = false
	var v := _page("Giải đấu", home)
	var head := UiKit.hbox(14)
	v.add_child(head)
	var about := UiKit.label("Tám người, thua một trận là dừng. Vô địch thì mở giải sau và nhận thưởng.", 19, UiKit.IVORY)
	about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	about.clip_text = true
	head.add_child(about)
	var row := UiKit.hbox(12)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(row)
	for i in Cup.CUPS.size():
		var c: Dictionary = Cup.CUPS[i]
		var b := MenuTile.new(c["name"], Lang.t("%s, %d ván\nChung kết: %s\nThưởng: %s") % [ClothPicker.HALLS[c["hall"]], c["race"], Lang.t(AiPlayer.NAMES[c["levels"][2] - 1]).to_lower(), Cup.prizes(i)],
			"", func():
				if Cup.under_way(i):
					Cup.take(i)
				elif Packs.for_cup(i) != "":
					packs(cups, Packs.for_cup(i))
					return
				else:
					Cup.enter(i)
				bracket())
		b.locked = Packs.for_cup(i) != "" and not Cup.under_way(i)
		b.small = 17
		b.trophy = Cup.picture(i)
		b.won = Cup.wins(i) > 0
		b.disabled = not Cup.open(i)
		b.fact = Lang.t("Đang đấu: %s") % Lang.t(Cup.ROUNDS[Cup.run_of(i)["round"]]).to_lower() if Cup.under_way(i) \
			else Lang.t("Vô địch %d lần") % Cup.wins(i) if b.won else Lang.t("Xem gói") if b.locked and Cup.open(i) else Lang.t("Tham gia") if Cup.open(i) else Lang.t("Chưa mở")
		row.add_child(b)


## Whom one meets next in the cup under way, or how it ended.
func bracket() -> void:
	var run := Cup.current()
	if run.is_empty():
		cups()
		return
	in_match = false
	var cup: Dictionary = Cup.CUPS[run["cup"]]
	var over := Cup.finished()
	var won: bool = run.get("out", true) == false
	var foe := Cup.opponent()
	var met := Cup.met(foe[0])
	var v := _page("%s, %s" % [Lang.t(cup["name"]), ClothPicker.HALLS[cup["hall"]]], cups)
	_root.add_child(Challenger.new(foe[0], won))
	_root.move_child(_root.get_child(-1), v.get_parent().get_index())
	var body := UiKit.hbox(36)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	var left := UiKit.vbox(8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 2.5
	body.add_child(left)
	left.add_child(Challenger.Draw.new(run))
	var col := UiKit.vbox(2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_END
	body.add_child(col)
	if over:
		col.add_child(UiKit.label("Bạn vô địch!" if won else Lang.t("Bạn dừng bước ở %s") % Lang.t(Cup.ROUNDS[run["round"]]).to_lower(), 26, UiKit.GOLD, UiKit.HEAD))
	var top := UiKit.hbox(12)
	col.add_child(top)
	top.add_child(UiKit.label(foe[0].to_upper(), 50, UiKit.IVORY, UiKit.LOUD))
	if met[0] + met[1] > 0:
		top.add_spacer(false)
		var so_far := UiKit.label(Lang.t("Bạn %d – %d") % [met[0], met[1]], 26, UiKit.RED if met[1] > met[0] else UiKit.IVORY, UiKit.HEAD)
		so_far.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(so_far)
	var words := Rivals.greeting(foe[0], met) if not over else Rivals.pick(Rivals.OUT if won else Rivals.THROUGH, met[0] + met[1])
	var say := UiKit.label("\u201c%s\u201d" % words, 23, UiKit.IVORY, UiKit.SAY)
	col.add_child(say)
	Challenger.speak(say)
	col.add_child(_gap(6))
	var id := Rivals.cue_of(foe[0], run["cup"], run["round"])
	col.add_child(Challenger.Brought.new(id, 300.0))
	var prize: bool = run["round"] == 2 and Cup.wins(run["cup"]) == 0
	col.add_child(UiKit.label(Lang.t("Cơ %s %d\u00a0sao, hạ được là của bạn" if prize else "Cơ %s %d\u00a0sao") % [CueParts.name_of(id), CueParts.stars_of(id)], 18, UiKit.GOLD if prize else UiKit.DIM))
	col.add_child(_gap(8))
	if over:
		col.add_child(UiKit.primary("Các giải đấu", func():
			Cup.leave()
			cups()))
		return
	col.add_child(UiKit.primary("Vào trận", func():
		choose_table({
			"mode": "cup", "hall": cup["hall"], "race": cup["race"], "ai": [0, foe[1]],
			"names": [GameSettings.read("match/name1"), foe[0]], "cue": id,
		}, bracket)))
	_confirmed(left, "Bỏ giải", func():
		Cup.leave()
		cups())


## A button that acts on its second press.
func _confirmed(v: Container, text: String, act: Callable) -> void:
	var b := UiKit.button(text, Callable(), 170, 52)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func():
		if b.text == text:
			b.text = Lang.t("Bấm lần nữa")
		else:
			act.call())
	v.add_child(b)


## `kind`: "match", "free" practice or a "drill".
func pause(kind: String) -> void:
	in_match = true
	var go := func(): resume.emit()
	var over_net := kind == "online"   # the match goes on meanwhile
	var v := _screen("Đang đấu" if over_net else "Tạm dừng", go, 0.55, true, "")
	v.add_child(UiKit.primary("Chơi tiếp", go, 320))
	for c in {
		"free": [[Lang.t("Đánh lại cú vừa rồi"), "undo"], [Lang.t("Tự xếp bi"), "_toggle_edit"], [Lang.t("Xếp lại bi"), "_rerack"], [Lang.t("Bài tập"), "pick_drill"]],
		"solo": [[Lang.t("Đánh lại cú vừa rồi"), "undo"], [Lang.t("Bỏ ván này, xếp ván mới"), "new_solo_rack"]],
		"drill": [[Lang.t("Đánh lại cú vừa rồi"), "undo"], [Lang.t("Làm lại bài này"), "_rerack"], [Lang.t("Thế bi khác"), "pick_drill"]],
	}.get(kind, []):
		v.add_child(UiKit.button(c[0], func(): command.emit(c[1]), 320))
	if not over_net:                   # (hall and cloth are chosen before a game, never in it)
		v.add_child(UiKit.button("Cửa hàng cơ", cues.bind(pause.bind(kind)), 320))
	v.add_child(UiKit.button("Cài đặt", settings.bind(pause.bind(kind)), 320))
	if over_net and not stranger.is_empty():
		v.add_child(UiKit.button("Báo cáo, chặn", about_stranger.bind(pause.bind(kind)), 320))
	var go_out := UiKit.button("Bỏ trận" if over_net and ranked else "Rời phòng" if over_net else "Về menu chính", Callable(), 320)
	go_out.pressed.connect(func():
		if over_net and ranked and not go_out.has_meta("sure"):
			go_out.set_meta("sure", true)
			go_out.text = Lang.t("Bỏ là thua, bấm lần nữa")
		else:
			quit_to_home.emit())
	v.add_child(go_out)


## Something this page shows has been changed by a key.
func refresh() -> void:
	if _root and _root.has_meta("again"):
		_root.get_meta("again").call()


func settings(from: Callable) -> void:
	var v := _screen("Cài đặt", from, 0.55, false) if in_match else _inner(_page("Bida Sim", home, "settings"), false, _tab if _tab in ["account", "about"] else "settings")
	v.custom_minimum_size.x = 700
	var tabs := PanelContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if in_match and _tab == "account":
		_tab = "play"
	UiKit.segments(tabs, [["play", "Chung"], ["look", "Hình và tiếng"]] + ([] if in_match else [["account", "Tài khoản"]]) + [["about", "Giới thiệu"]], _tab, func(t):
		_tab = t
		settings(from), 160, 50)
	v.add_child(tabs)
	v.add_child(_gap(8))
	match _tab:
		"play":
			_language(v, settings.bind(from))
			_choice(v, "Kiểu đánh", "control/style", [["stroke", "Đẩy cơ"], ["drag", "Kéo-thả"], ["slider", "Thanh lực"]])
			_slider(v, "Tốc độ ngắm", "control/aim", 0.1, 2.0, 0.1, "%.1f", 1.0)
			_slider(v, "Độ nhạy lực", "control/stroke", 0.3, 2.0, 0.1, "%.1f", 1.0)
			var out: int = GameSettings.read("online/blocked").size()
			if out > 0:
				_confirmed(v, Lang.t("Bỏ chặn %d người") % out, func():
					GameSettings.write("online/blocked", [])
					settings(from))
		"look":
			_root.set_meta("again", settings.bind(from))
			if not GameSettings.mobile():
				_choice(v, "Màn hình", "video/screen", [["full", "Toàn màn hình"], ["window", "Cửa sổ"]])
			_choice(v, "Đồ họa", "video/graphics", [["auto", "Tự động"], ["low", "Thấp"], ["medium", "Vừa"], ["high", "Cao"]] + [["ultra", "Ultra"]])
			_choice(v, "Giới hạn FPS", "video/max_fps", [[0, "Theo màn hình"], [60, "60"]])
			_slider(v, "Cỡ bi khi ngắm", "video/aim_zoom", 1.0, GameSettings.aim_zoom_most(), 0.1, "%.0f%%", 100.0)
			_choice(v, "Nhòe nền sau bàn", "video/soft_hall", [[true, "Bật"], [false, "Tắt"]])
			_choice(v, "Cảnh quay mở đầu", "video/intro", [[true, "Bật"], [false, "Tắt"]])
			_choice(v, "Hiện FPS", "video/fps", [[false, "Tắt"], [true, "Bật"]])
			_slider(v, "Âm lượng", "sound/volume", 0.0, 1.0, 0.05, "%.0f%%", 100.0)
			_slider(v, "Hiệu ứng (SFX)", "sound/sfx", 0.0, 1.0, 0.05, "%.0f%%", 100.0)
			_choice(v, "Tiếng menu", "sound/ui", [[true, "Bật"], [false, "Tắt"]])
		"account":
			_account(v)
		"about":
			_maker(v)
			for p in [["privacy", Lang.t("Chính sách quyền riêng tư"), Lang.t("Game lưu gì và không lưu gì")], ["terms", Lang.t("Điều khoản sử dụng"), Lang.t("Bạn được làm gì với game")]]:
				v.add_child(_line(p[1], p[2], "", UiKit.DIM, func(): _read(p[1], Legal.page(p[0]), settings.bind(from)), 700, 72))
			v.add_child(_line("Giấy phép", "Phần mềm và phông chữ của người khác có trong game", "", UiKit.DIM, notices.bind(from), 700, 72))


## Who made the game.
func _maker(v: Container) -> void:
	var row := UiKit.hbox(20)
	v.add_child(row)
	var logo := TextureRect.new()
	logo.texture = preload("res://assets/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	logo.custom_minimum_size = Vector2(54.0 * logo.texture.get_width() / logo.texture.get_height(), 54)
	row.add_child(logo)
	var words := UiKit.vbox(0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(words)
	words.add_child(UiKit.label(Lang.t("Tác giả: %s") % MAKER, 27, UiKit.GOLD, UiKit.HEAD))
	words.add_child(UiKit.label("Ý tưởng, thiết kế và phát triển game", 18, UiKit.DIM))
	v.add_child(_gap(6))


## Nobody plays without an account: this is all there is until one is in.
func door() -> void:
	in_match = false
	var v := _inner(_page("Bida Sim", Callable()), false, "account")
	_root.set_meta("page", "door")
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_language(v, door)
	v.add_child(_gap(8))
	if account.state == Account.IN:
		v.add_child(UiKit.label("Đang lấy đồ của bạn về máy này…", 24, UiKit.IVORY))
		return
	_account(v)
	v.add_child(_gap(8))
	var row := UiKit.hbox(12)
	v.add_child(row)
	for p in [["privacy", Lang.t("Chính sách quyền riêng tư")], ["terms", Lang.t("Điều khoản sử dụng")]]:
		row.add_child(UiKit.button(p[1], func(): _read(p[1], Legal.page(p[0]), door), 0, 50))
	if not GameSettings.mobile():
		row.add_child(UiKit.button("Thoát", ask_quit, 120, 50))


## Signed in or not, and what that means.
func _account(v: Container) -> void:
	var say := func(text: String, size := 21, color := UiKit.IVORY):
		var l := UiKit.label(text, size, color)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 700
		v.add_child(l)
	var press := func(b: Button):
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(b)
	match account.state:
		Account.OUT:
			say.call(Lang.t("Máy này đã bị đăng xuất. Đăng nhập lại để lưu tiếp, đồ của bạn vẫn còn.") if account.lapsed() else Lang.t("Đăng nhập để vào chơi. Xu, cơ, cúp và hạng nằm trong tài khoản, đổi máy hay cài lại game vẫn còn."))
			if account.busy():
				var wait := UiKit.hbox(14)
				wait.custom_minimum_size.y = 62
				wait.add_child(UiKit.spinner(22))
				wait.add_child(UiKit.label("Đang mở trang đăng nhập Google…", 22, UiKit.IVORY))
				v.add_child(wait)
			else:
				press.call(UiKit.primary("Đăng nhập bằng Google", account.sign_in, 360))
			say.call(Lang.t("Chỉ cần đăng nhập một lần, sau đó không có mạng vẫn chơi được."), 19, UiKit.DIM)
			say.call(Lang.t("Game lấy tên và ảnh Google để hiện ở góc menu của bạn, người chơi khác không thấy. Game không lấy email."), 19, UiKit.DIM)
		Account.WAITING:
			if account.code == "":
				say.call(Lang.t("Chọn tài khoản Google của bạn. Xong là game tự vào."))
			else:
				say.call(Lang.t("Trình duyệt vừa mở. Trang đó phải hiện đúng số này:"))
				v.add_child(UiKit.label(account.code, 84, UiKit.GOLD, UiKit.LOUD))
			say.call(Lang.t("Đang chờ bạn đăng nhập xong…"), 19, UiKit.DIM)
			var row := UiKit.hbox(12)
			row.add_child(UiKit.button("Mở lại trang", account.open_again, 200))
			row.add_child(UiKit.button("Thôi", account.give_up, 140))
			v.add_child(row)
		Account.IN:
			var me := UiKit.hbox(18)
			v.add_child(me)
			var face := Control.new()
			face.custom_minimum_size = Vector2(76, 76)
			face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			face.draw.connect(func(): Profile.face(face, Vector2(38, 38), 37.0, account))
			me.add_child(face)
			var words := UiKit.vbox(0)
			words.alignment = BoxContainer.ALIGNMENT_CENTER
			me.add_child(words)
			if account.called() != "":
				words.add_child(UiKit.label(account.called(), 30, UiKit.IVORY, UiKit.HEAD))
			words.add_child(UiKit.label("Đã đăng nhập bằng Google.", 19, UiKit.DIM))
			if Nick.mine() != "":
				words.add_child(UiKit.label(Lang.t("Tên khi chơi online: %s") % Nick.mine(), 19, UiKit.DIM))
			if account.trouble == "":
				say.call(Lang.t("Đang lưu…") if account.saved_at() == "" else Lang.t("Đã lưu lúc %s.") % account.saved_at(), 19, UiKit.DIM)
			v.add_child(_gap(6))
			_confirmed(v, Lang.t("Đăng xuất"), account.sign_out)
			say.call(Lang.t("Đăng xuất thì máy này trở về như mới, đồ của bạn vẫn nằm trong tài khoản."), 19, UiKit.DIM)
			v.add_child(_gap(6))
			press.call(UiKit.button("Xóa tài khoản", deleting, 170, 52))
			say.call(Lang.t("Xóa tài khoản là mất hết xu, cơ, cúp và hạng, không lấy lại được."), 19, UiKit.DIM)
	if account.trouble != "":
		say.call(account.trouble, 20, Color("ff7a66"))


## The account goes only after its captcha has been typed: nobody gets there by a slip.
func deleting() -> void:
	var v := _screen("Xóa tài khoản", settings.bind(home), 0.35, false, "Quay lại", "about")
	var say := func(text: String, size: int, color: Color) -> Label:
		var l := UiKit.label(text, size, color)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 600
		v.add_child(l)
		return l
	say.call(Lang.t("Xóa tài khoản là mất hết xu, cơ, cúp và hạng, không lấy lại được."), 22, UiKit.IVORY)
	var puzzle := Captcha.new()
	puzzle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(puzzle)
	var hint: Label = say.call(Lang.t("Gõ năm ký tự trên các bi để xóa."), 19, UiKit.DIM)
	var row := UiKit.hbox(12)
	v.add_child(row)
	var e := Nick.field()
	e.custom_minimum_size = Vector2(200, 54)
	row.add_child(e)
	var go := UiKit.button("Xóa hẳn", Callable(), 200, 54)
	go.disabled = true
	row.add_child(go)
	row.add_child(UiKit.button("Đổi mã khác", func():
		puzzle.anew()
		e.text = ""
		go.disabled = true, 180, 54))
	e.text_changed.connect(func(_t): go.disabled = e.text.length() != Captcha.LONG)
	var act := func():
		if go.disabled:
			return
		if puzzle.solved(e.text):
			settings(home)
			account.delete()
			return
		puzzle.anew()
		e.text = ""
		go.disabled = true
		hint.text = Lang.t("Chưa đúng, thử mã mới nhé.")
	go.pressed.connect(act)
	e.text_submitted.connect(func(_t): act.call())


## Before the first game on a phone or tablet. There is no way round it.
func consent() -> void:
	var v := _screen("Trước khi chơi", Callable(), 0.35, false, "", "about")
	_language(v, consent)
	for t in [Lang.t("Cần đăng nhập bằng Google để chơi. Game chỉ lấy tên và ảnh, không lấy email."),
			Lang.t("Tiến trình, xu và hạng được giữ trên máy chủ theo tài khoản của bạn."),
			Lang.t("Khi chơi online, người khác thấy tên bạn đặt. Phòng công khai thì ai cũng thấy.")]:
		var l := UiKit.label(t, 22)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 700
		v.add_child(l)
	v.add_child(_gap(6))
	for p in [["privacy", Lang.t("Chính sách quyền riêng tư")], ["terms", Lang.t("Điều khoản sử dụng")]]:
		var b := UiKit.button(Lang.t("Đọc %s") % Lang.t(p[1]).to_lower(), func(): _read(p[1], Legal.page(p[0]), consent), 420, 56)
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


## The cues, to look at and to choose from.
func cues(from: Callable) -> void:
	var v := _page("Cửa hàng cơ", from) if in_match else _page("Bida Sim", home, "cues")
	if Packs.on_sale() and not in_match:
		v.add_theme_constant_override("separation", 12)
		v.add_child(_shelves("cues"))
	var shop := CueShop.new()
	shop.to_packs.connect(packs.bind(cues.bind(from), "all"))
	shop.with_cups = not in_match
	shop.changed.connect(settings_changed.emit)
	shop.to_cups.connect(cups)
	v.add_child(shop)


## The two parts of the shop.
func _shelves(now: String) -> PanelContainer:
	var tabs := PanelContainer.new()
	UiKit.segments(tabs, [["cues", "Cơ"], ["packs", "Gói"]], now, func(t):
		if t != now:
			(cues if t == "cues" else packs).call(home), 150, 48)
	tabs.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return tabs


## The packs. `need`: the one that what was pressed takes, `why`: and why; "": come to look.
func packs(from: Callable, need := "", why := "") -> void:
	in_match = false
	var v := _page("Gói mở khóa", from) if need != "" else _page("Bida Sim", home, "cues")
	if need == "":
		v.add_theme_constant_override("separation", 12)
		v.add_child(_shelves("packs"))
	else:
		v.add_child(UiKit.label(why if why != "" else Lang.t("Phần này nằm trong gói %s.") % Packs.name_of(need), 21, UiKit.IVORY))
	var row := UiKit.hbox(16)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(row)
	for which: String in Packs.NAMES:
		row.add_child(PackCard.new(which, which == need or need == "" and which == "all", account.store))
	var words := Lang.t("Mua một lần, dùng mãi trên mọi máy của bạn.")
	var foot := UiKit.label(words, 18, UiKit.IVORY)
	var last := UiKit.hbox(14)
	v.add_child(last)
	last.add_child(_plate([foot], 34))
	last.add_spacer(false)
	var store := account.store
	if not store.here():
		return
	var back := UiKit.button("Khôi phục gói đã mua", store.restore, 230, 46)
	last.add_child(back)
	var had := Packs.held
	var show_ := func():
		if Packs.held != had:          # it is theirs now: on to what they wanted
			UiSound.play("go")
			(from if need != "" and Packs.bought(need) else packs.bind(home)).call()
			return
		back.disabled = store.busy
		foot.text = Lang.t("Đang hỏi App Store…") if store.busy else store.trouble if store.trouble != "" else words
		foot.add_theme_color_override("font_color", UiKit.GOLD if store.busy or store.trouble != "" else UiKit.IVORY)
	store.look()
	show_.call()
	_root.tree_exiting.connect(func(): store.changed.disconnect(show_))
	store.changed.connect(show_, CONNECT_DEFERRED)


# ---- pieces -------------------------------------------------------------------
## A page of its own, all over the screen: a name, a way back or the tabs at the top, tiles
## under it. `tab`: which of the tabs this is. `live`: it gets a window on the table.
func _page(title: String, back_to: Callable, tab := "", live := false, back := "Quay lại") -> VBoxContainer:
	close()
	hall = ""
	Motion.turn("%s %s" % [tab, _tab if tab == "settings" else ""] if tab != "" else title)
	scene.emit("table" if live else "home")
	_back = back_to
	var ground := MenuGround.new(BEHIND.get(tab, BEHIND.get(title, "versus")))
	ground.theme = UiKit.theme()
	ground.set_meta("page", "account" if tab == "settings" and _tab == "account" else tab)
	add_child(ground)
	_root = ground
	var hold := MarginContainer.new()
	hold.set_anchors_preset(Control.PRESET_FULL_RECT)
	ground.add_child(hold)
	var v := UiKit.vbox(12)
	hold.add_child(v)
	var head := UiKit.hbox(12)
	v.add_child(head)
	head.custom_minimum_size.y = 62
	if tab != "":
		v.add_theme_constant_override("separation", 14 if UiKit.phone() else 26)      # the page stands clear of the tabs
		var logo := TextureRect.new()
		logo.texture = preload("res://assets/logo.png")
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		logo.custom_minimum_size = Vector2(36.0 * logo.texture.get_width() / logo.texture.get_height(), 36)
		logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(logo)
		head.add_child(_gap(0))
		for i in [["home", "Chơi", home], ["cues", "Cửa hàng", cues.bind(home)], ["settings", "Cài đặt", settings.bind(home)]]:
			var b := UiKit.button(Lang.t(i[1]).to_upper(), i[2] if i[0] != tab else Callable(), 0, 50, "TabOn" if i[0] == tab else "Tab")
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			head.add_child(b)
			if i[0] == tab:
				b.add_child(Motion.TabLine.new())
		head.add_spacer(false)
		head.add_child(Profile.new(account, func():    # who is playing, in the corner
			_tab = "account"
			settings(home)))
		if not GameSettings.mobile():   # phone apps do not quit themselves
			head.add_child(_corner("Thoát", ask_quit))
	else:
		var l := UiKit.label(title, 52, UiKit.IVORY, UiKit.LOUD)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_constant_override("line_spacing", 0)
		head.add_child(l)
		Motion.TabLine.forget()
		if Motion.fresh:
			Motion.enter(l, 0.0, Vector2(-44, 0))
		if title == "Cửa hàng cơ":
			head.add_child(PurseView.Chip.new())
		if back_to.is_valid():
			head.add_child(_corner(back, back_to))
	hold.set_meta("foot", tab == "home")
	_fit_page(hold)
	_fit_page.call_deferred(hold)
	if Motion.fresh:
		Motion.enter_all.call_deferred(v, head)   # (when the page has been built)
	return v


func _corner(text: String, act: Callable) -> Button:
	var b := UiKit.button(text, act, 120, 46)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


## The margins of a page, clear of a notch; one too large for the display is shrunk.
func _fit_page(hold: MarginContainer) -> void:
	if not is_instance_valid(hold) or not hold.is_inside_tree():
		return
	var room := hold.get_viewport_rect().size
	var s := 1.0
	for i in 2:
		var air := Vector2.ZERO if UiKit.phone() else room * Vector2(0.075, 0.075)   # (the picture behind shows round it)
		var side := int(maxf(maxf(36.0, air.x), UiKit.safe_inset().x + 8.0) / s)
		hold.add_theme_constant_override("margin_left", side)
		hold.add_theme_constant_override("margin_right", side)
		hold.add_theme_constant_override("margin_top", int((14.0 if UiKit.phone() else maxf(24.0, air.y * 0.8)) / s))
		var foot := 0.0        # (the first page ends above the cue ball of the picture behind it)
		if hold.get_meta("foot", false):
			foot = room.y * (0.17 if UiKit.phone() else 0.155)
		hold.add_theme_constant_override("margin_bottom", int(maxf(maxf(maxf(22.0, air.y), UiKit.safe_inset().y), foot) / s))
		var need := hold.get_combined_minimum_size()
		s = minf(1.0, minf(room.x / need.x, room.y / need.y) * s if i == 1 and s < 1.0 else minf(room.x / need.x, room.y / need.y))
	if s < 1.0:
		hold.set_anchors_preset(Control.PRESET_TOP_LEFT)
		hold.scale = Vector2(s, s)
		hold.size = room / s


func _column(row: Container, ratio: float) -> VBoxContainer:
	var v := UiKit.vbox(12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_stretch_ratio = ratio
	row.add_child(v)
	return v


## The rest of a page, for rows one under another.
func _rest(page: VBoxContainer, gap: int) -> VBoxContainer:
	var v := UiKit.vbox(gap)
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(v)
	return v


## A dark card over the rest of a page, for words and numbers. `middle`: a few things in the
## middle of it. `still`: a picture beside it (Still).
func _inner(page: VBoxContainer, middle := false, still := "") -> VBoxContainer:
	var v := UiKit.vbox()
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var card := PanelContainer.new()
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Slant.Box.new(Slant.GLASS, Slant.GLASS_LOW, 24).flat())
	if middle:
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.custom_minimum_size.x = 420
		v.child_entered_tree.connect(func(c: Node):
			if c is Label:
				c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER)
	var clear := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		clear.add_theme_constant_override(side, 12)
	card.add_child(clear)
	clear.add_child(v)
	if still == "":
		page.add_child(card)
		return v
	var row := UiKit.hbox(20)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(row)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(card)
	_still(row, still)
	return v


func _still(row: Container, what: String) -> void:
	var s := Still.new(what)
	s.custom_minimum_size.x = 210
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_stretch_ratio = 1.3 if what == "wait" else 0.72
	row.add_child(s)


## In a match a fresh sheet down the left side, its edge a rail of the table, with a title
## and a way back; else a page. `narrow`: a short list of buttons.
func _screen(title: String, back_to: Callable, dim := 0.35, narrow := true, back := "Quay lại", still := "") -> VBoxContainer:
	if not in_match:
		return _inner(_page(title, back_to, "", false, back), narrow, still)
	close()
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
	var l := UiKit.label(title, 54, UiKit.IVORY, UiKit.LOUD)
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
	l.custom_minimum_size.x = 236 if in_match else 260
	h.add_child(l)
	h.add_child(c)
	v.add_child(h)


## The game as it is set (MatchFlow.play_as).
static func chosen_game() -> Dictionary:
	var den: bool = GameSettings.read("match/game") == "den"
	return {"game": GameSettings.read("match/game"), "race": GameSettings.read("match/points" if den else "match/race"),
		"nine": GameSettings.read("match/nine"), "strict": GameSettings.read("match/strict"), "lift": GameSettings.read("match/lift")}


## Buttons of which one is on, bound to a setting. `options` = [[value, text], ...].
func _choice(v: Container, title: String, key: String, options: Array) -> void:
	var track := PanelContainer.new()
	UiKit.segments(track, options, GameSettings.read(key), func(value):
		GameSettings.write(key, value)
		settings_changed.emit(), 84)
	_row(v, title, track)


## Which language; the page (`again`) comes back in it.
func _language(v: Container, again: Callable) -> void:
	var track := PanelContainer.new()
	UiKit.segments(track, Lang.CHOICES, "en" if Lang.english else "vi", func(id):
		GameSettings.write("game/lang", id)
		Lang.apply()
		again.call_deferred(), 130)
	_row(v, "Ngôn ngữ (Language)", track)


func _slider(v: Container, title: String, key: String, lo: float, hi: float, step: float, fmt: String, mul: float) -> void:
	var h := UiKit.hbox(16)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = GameSettings.read(key)
	s.custom_minimum_size = Vector2(340 if in_match else 400, 44)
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
